// SPDX-License-Identifier: GPL-2.0
/*
 * Devuan Mobile - apagamento de tela e suspensao automatica (cebu)
 *
 * O Phosh sem gnome-session nao tem o GnomeIdleMonitor, entao ninguem apaga
 * a tela nem suspende sozinho. Este daemon observa /dev/input/event*:
 *   - depois de org.gnome.desktop.session idle-delay sem eventos, apaga e
 *     tranca a tela via org.gnome.ScreenSaver.SetActive(true);
 *   - depois de IDLE_BATTERY s (bateria, padrao 180) ou IDLE_AC s (AC/USB,
 *     padrao 900) com a tela apagada, chama loginctl suspend (a menos que
 *     haja audio tocando - PCM RUNNING);
 *   - qualquer evento de entrada (toque, Power, volume) acende a tela de
 *     novo via SetActive(false).
 * Roda como devuan dentro da sessao. SUSPEND_ONCE=1 serve para testes.
 */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <glob.h>
#include <linux/input.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define MAX_DEV 24

static int fds[MAX_DEV];
static int nfds;
static volatile sig_atomic_t stop;

static void on_sig(int s) { (void)s; stop = 1; }

static long long now_ms(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (long long)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

static void open_inputs(void)
{
	glob_t g;
	if (glob("/dev/input/event*", 0, NULL, &g) != 0)
		return;
	for (size_t i = 0; i < g.gl_pathc && nfds < MAX_DEV; i++) {
		int fd = open(g.gl_pathv[i], O_RDONLY | O_NONBLOCK | O_CLOEXEC);
		if (fd >= 0)
			fds[nfds++] = fd;
	}
	globfree(&g);
}

static int run_cmd(char *const argv[])
{
	pid_t p = fork();
	int st;

	if (p == 0) {
		int dn = open("/dev/null", O_RDWR);
		if (dn >= 0) {
			dup2(dn, STDIN_FILENO);
			dup2(dn, STDOUT_FILENO);
			dup2(dn, STDERR_FILENO);
		}
		execvp(argv[0], argv);
		_exit(127);
	}
	if (p < 0)
		return -1;
	while (waitpid(p, &st, 0) < 0 && errno == EINTR) {
		if (stop)
			break;
	}
	return st;
}

static void screen_set(int on)
{
	char *on_argv[] = { "busctl", "--user", "call", "org.gnome.ScreenSaver",
		"/org/gnome/ScreenSaver", "org.gnome.ScreenSaver", "SetActive",
		"b", "true", NULL };
	char *off_argv[] = { "busctl", "--user", "call", "org.gnome.ScreenSaver",
		"/org/gnome/ScreenSaver", "org.gnome.ScreenSaver", "SetActive",
		"b", "false", NULL };

	run_cmd(on ? on_argv : off_argv);
}

static int audio_playing(void)
{
	glob_t g;
	int playing = 0;

	if (glob("/proc/asound/card*/pcm*p/sub0/status", 0, NULL, &g) != 0)
		return 0;
	for (size_t i = 0; i < g.gl_pathc && !playing; i++) {
		FILE *f = fopen(g.gl_pathv[i], "r");
		char line[128];

		if (!f)
			continue;
		while (fgets(line, sizeof(line), f)) {
			if (!strncmp(line, "state: RUNNING", 14)) {
				playing = 1;
				break;
			}
		}
		fclose(f);
	}
	globfree(&g);
	return playing;
}

static int ac_online(void)
{
	glob_t g;
	int ac = 0;

	if (glob("/sys/class/power_supply/*/online", 0, NULL, &g) != 0)
		return 0;
	for (size_t i = 0; i < g.gl_pathc && !ac; i++) {
		/* O driver Type-C (tcpm) registra um "tcpm-source-psy-*" que
		 * representa a saida VBUS (OTG), nao a alimentacao de entrada;
		 * ele fica online=1 e faria o aparelho achar que esta sempre
		 * na tomada. So contam as fontes de entrada reais. */
		if (strstr(g.gl_pathv[i], "tcpm-source-psy"))
			continue;
		FILE *f = fopen(g.gl_pathv[i], "r");
		int v = -1;

		if (!f)
			continue;
		if (fscanf(f, "%d", &v) == 1 && v == 1)
			ac = 1;
		fclose(f);
	}
	globfree(&g);
	return ac;
}

static int read_idle_delay(void)
{
	int val = 120;
	FILE *p = popen("gsettings get org.gnome.desktop.session idle-delay 2>/dev/null", "r");

	if (p) {
		char buf[64];

		if (fgets(buf, sizeof(buf), p)) {
			char *s = strchr(buf, ' ');
			val = atoi(s ? s + 1 : buf);
		}
		pclose(p);
	}
	if (val < 15)
		val = 15;
	if (val > 1800)
		val = 1800;
	return val;
}

int main(void)
{
	long long idle_battery = getenv("IDLE_BATTERY") ? atoll(getenv("IDLE_BATTERY")) : 180;
	long long idle_ac = getenv("IDLE_AC") ? atoll(getenv("IDLE_AC")) : 900;
	int once = getenv("SUSPEND_ONCE") != NULL;
	long long last_activity, blank_since = 0, last_delay_check = 0;
	int blanked = 0, idle_delay = 120;
	struct sigaction sa = {};

	setenv("LC_ALL", "C", 1);
	sa.sa_handler = on_sig;
	sigemptyset(&sa.sa_mask);
	sigaction(SIGTERM, &sa, NULL);
	sigaction(SIGINT, &sa, NULL);
	sigaction(SIGHUP, &sa, NULL);

	open_inputs();
	if (!nfds) {
		fprintf(stderr, "autosuspend: nenhum /dev/input/event* acessivel\n");
		return 1;
	}
	last_activity = now_ms();
	fprintf(stderr, "autosuspend: %d entrada(s); bateria=%llds ac=%llds once=%d\n",
		nfds, idle_battery, idle_ac, once);

	while (!stop) {
		struct pollfd pf[MAX_DEV];
		long long now, idle;

		for (int i = 0; i < nfds; i++) {
			pf[i].fd = fds[i];
			pf[i].events = POLLIN;
			pf[i].revents = 0;
		}
		if (poll(pf, nfds, 1000) > 0) {
			for (int i = 0; i < nfds; i++) {
				if (!(pf[i].revents & POLLIN))
					continue;
				for (;;) {
					struct input_event ev;

					if (read(fds[i], &ev, sizeof(ev)) != (ssize_t)sizeof(ev))
						break;
					if (ev.type != EV_SYN)
						last_activity = now_ms();
				}
			}
		}
		now = now_ms();
		idle = now - last_activity;
		if (!last_delay_check || now - last_delay_check > 10000) {
			idle_delay = read_idle_delay();
			last_delay_check = now;
		}
		if (!blanked) {
			if (idle >= (long long)idle_delay * 1000) {
				screen_set(1);
				blanked = 1;
				blank_since = now;
				fprintf(stderr, "autosuspend: tela apagada (ocioso %llds)\n", idle / 1000);
				fflush(stderr);
			}
		} else if (idle < 1500) {
			screen_set(0);
			blanked = 0;
			blank_since = 0;
			fprintf(stderr, "autosuspend: tela acesa (atividade)\n");
			fflush(stderr);
		} else {
			long long limit = (ac_online() ? idle_ac : idle_battery) * 1000;

			if (now - blank_since >= limit && !audio_playing()) {
				char *argv[] = { "loginctl", "suspend", NULL };

				fprintf(stderr, "autosuspend: suspendendo (tela apagada ha %llds)\n",
					(now - blank_since) / 1000);
				fflush(stderr);
				run_cmd(argv);
				fprintf(stderr, "autosuspend: retomado\n");
				fflush(stderr);
				if (once) {
					screen_set(0);
					blanked = 0;
					last_activity = now_ms();
				} else {
					/* Mantem a tela apagada ate o usuario interagir. */
					last_activity = now_ms() - (long long)idle_delay * 1000;
					blank_since = now_ms();
				}
			}
		}
	}
	fprintf(stderr, "autosuspend: encerrado\n");
	return 0;
}
