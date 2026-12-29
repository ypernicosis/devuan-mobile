#!/usr/bin/env bash
# Devuan Mobile - build do rootfs arm64 (Devuan Excalibur, sem systemd) para motorola-cebu.
# Executado DENTRO do container arm64 criado por mobile/docker/builder.Dockerfile.
#
# Variáveis:
#   ROOT  = árvore do repositório (somente leitura; overlay/packages/keyring)  [default /repo]
#   BUILD = diretório de trabalho gravável em volume Linux (rootfs + artefatos) [default /build]
#
# O rootfs PRECISA ser construído em filesystem Linux (volume Docker), não em bind mount
# do macOS: o virtiofs não suporta todas as operações que o dpkg/debootstrap fazem
# (hardlinks/xattrs/dispositivos), e o debootstrap falha com "tar failed".
set -euo pipefail

ROOT="${ROOT:-/repo}"
BUILD="${BUILD:-/build}"
ROOTFS="$BUILD/rootfs"
SUITE="${SUITE:-excalibur}"
MIRROR="${MIRROR:-https://packages.devuan.org/merged}"
KEYRING="${KEYRING:-$ROOT/mobile/docker/devuan-archive-keyring.gpg}"
OVERLAY="${OVERLAY:-$ROOT/extra/motorola-cebu}"
OUT_ZST="$BUILD/devuan-mobile-cebu-rootfs.tar.zst"
OUT_GZ="$BUILD/devuan-mobile-cebu-rootfs.tar.gz"
PKGLIST="$BUILD/devuan-mobile-cebu-packages.txt"
CHROOT_ENV=(/usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root TERM=linux LANG=C.UTF-8 LC_ALL=C.UTF-8 DEBIAN_FRONTEND=noninteractive)

log() { printf '\n==> %s\n' "$*"; }

cleanup() {
    for m in proc dev/pts dev sys; do
        mountpoint -q "$ROOTFS/$m" 2>/dev/null && umount -l "$ROOTFS/$m" 2>/dev/null || true
    done
}
trap cleanup EXIT

log "Limpando rootfs anterior em $ROOTFS"
rm -rf "$ROOTFS" "$OUT_ZST" "$OUT_GZ" "$PKGLIST" "$BUILD/SHA256SUMS"
mkdir -p "$BUILD" "$ROOTFS"

log "debootstrap $SUITE arm64 (minbase) via $MIRROR"
debootstrap --arch=arm64 --variant=minbase \
    --keyring="$KEYRING" "$SUITE" "$ROOTFS" "$MIRROR"

log "Configurando APT, DNS e pontos de montagem"
cat > "$ROOTFS/etc/apt/sources.list" <<EOF
deb $MIRROR $SUITE main contrib non-free non-free-firmware
deb $MIRROR $SUITE-updates main contrib non-free non-free-firmware
deb $MIRROR $SUITE-security main contrib non-free non-free-firmware
EOF
# DNS do container (rede do Docker) para o apt dentro do chroot; ao final gravamos
# um resolv.conf neutro no artefato.
cp -L /etc/resolv.conf "$ROOTFS/etc/resolv.conf"
mount -t proc proc "$ROOTFS/proc"
mount --bind /sys "$ROOTFS/sys"
mount --bind /dev "$ROOTFS/dev"
mount --bind /dev/pts "$ROOTFS/dev/pts"

# Impede que postinsts tentem iniciar serviços durante o build.
printf '#!/bin/sh\nexit 101\n' > "$ROOTFS/usr/sbin/policy-rc.d"
chmod +x "$ROOTFS/usr/sbin/policy-rc.d"

mapfile -t PKGS < <(grep -h -v -E '^[[:space:]]*(#|$)' \
    "$ROOT/mobile/packages/mobile.list" "$ROOT/mobile/packages/cebu.list" \
    | sed 's/[[:space:]]*#.*$//' | sed '/^[[:space:]]*$/d')

log "APT update + instalação de ${#PKGS[@]} pacotes (Phosh, apps, ferramentas)"
chroot "$ROOTFS" "${CHROOT_ENV[@]}" apt-get update -qq
chroot "$ROOTFS" "${CHROOT_ENV[@]}" apt-get install -y --no-install-recommends "${PKGS[@]}"

log "Removendo policy-rc.d e conferindo ausência do systemd"
rm -f "$ROOTFS/usr/sbin/policy-rc.d"
if chroot "$ROOTFS" dpkg-query -W -f='${Status}\n' systemd 2>/dev/null | grep -q "install ok installed"; then
    echo "ERRO: pacote systemd foi instalado (não deveria)" >&2
    exit 1
fi
# O pacote udev no Excalibur é transitório para eudev; garanta o daemon presente.
chroot "$ROOTFS" dpkg-query -W -f='${Package} ${Version}\n' | sort > "$PKGLIST"
log "Pacotes instalados: $(wc -l < "$PKGLIST")"
{
    echo "--- init ---"
    chroot "$ROOTFS" readlink -f /sbin/init
    echo "--- systemd presente? ---"
    if chroot "$ROOTFS" dpkg-query -W -f='${Status}\n' systemd 2>/dev/null | grep -q "install ok installed"; then
        echo "SIM (inesperado)"
    else
        echo "não (ok)"
    fi
    echo "--- versões-chave ---"
    chroot "$ROOTFS" dpkg-query -W -f='${Package} ${Version}\n' \
        base-files phosh phoc phrog phosh-osk-stub eudev seatd elogind \
        network-manager firmware-qcom-soc 2>/dev/null || true
} > "$BUILD/devuan-mobile-cebu-checks.txt"
cat "$BUILD/devuan-mobile-cebu-checks.txt"

log "Aplicando overlay extra/motorola-cebu"
cp -a "$OVERLAY/." "$ROOTFS/"
# O pacote foot traz 3 entradas de desktop (foot, footclient, foot-server);
# no grid/Phosh deixamos so o "Terminal" (overlay foot.desktop).
rm -f "$ROOTFS/usr/share/applications/footclient.desktop" \
      "$ROOTFS/usr/share/applications/foot-server.desktop"
# O overlay pode vir de um checkout do usuario (ex.: uid 1000 no celular):
# tudo que ele instala em /etc e /usr tem de pertencer ao root.
chown -R root:root "$ROOTFS/etc" "$ROOTFS/usr"
# Biblioteca do stack de sensores (libssc/libhexagonrpc) e dados do SSC do root
# do rootfs (não do uid do host que montou o overlay).
chown -R root:root "$ROOTFS/usr/share/qcom/sm6115/Motorola/cebu" 2>/dev/null || true
chmod -R u+rwX,go+rX "$ROOTFS/usr/share/qcom/sm6115/Motorola/cebu" 2>/dev/null || true
chmod 755 "$ROOTFS/usr/local/bin/devuan-mobile-session" \
          "$ROOTFS/usr/local/bin/devuan-mobile-info" \
          "$ROOTFS/usr/local/bin/devuan-mobile-radio-fixup.sh" \
          "$ROOTFS/usr/local/bin/devuan-mobile-audio-probe.sh" \
          "$ROOTFS/usr/local/bin/devuan-mobile-sensors-start.sh" \
          "$ROOTFS/usr/local/bin/rmtfs" \
          "$ROOTFS/usr/local/bin/tqftpserv" \
          "$ROOTFS/usr/local/bin/qrtr-lookup" \
          "$ROOTFS/usr/local/bin/devuan-mobile-bt-audio" \
          "$ROOTFS/usr/local/bin/devuan-mobile-autosuspend" \
          "$ROOTFS/etc/init.d/devuan-mobile-phosh" \
          "$ROOTFS/etc/init.d/devuan-mobile-msm" \
          "$ROOTFS/etc/init.d/devuan-mobile-resize" \
          "$ROOTFS/etc/init.d/gnss-bridged" \
          "$ROOTFS/usr/bin/gnss-bridged" \
          "$ROOTFS/etc/elogind/system-sleep/50-usb-gadget.sh"
# Fuso padrao do aparelho (o overlay ja traz etc/timezone e o symlink).
ln -sf /usr/share/zoneinfo/America/Sao_Paulo "$ROOTFS/etc/localtime"

log "Criando usuário padrão (devuan/1234; root/toor) e habilitando sessão"
chroot "$ROOTFS" /bin/bash -eu <<'EOS'
for g in sudo video render input audio netdev plugdev bluetooth dialout cdrom floppy geoclue dmail; do
    getent group "$g" >/dev/null || groupadd -r "$g"
done
id devuan >/dev/null 2>&1 || useradd -m -s /bin/bash \
    -G sudo,video,render,input,audio,netdev,plugdev,bluetooth,dialout,cdrom,floppy devuan
echo 'root:toor' | chpasswd
echo 'devuan:1234' | chpasswd
# Config do terminal foot para o usuario criado (tela 720x1640, escala 2)
install -d -m 755 -o devuan -g devuan /home/devuan/.config/foot
install -m 644 -o devuan -g devuan /etc/skel/.config/foot/foot.ini \
    /home/devuan/.config/foot/foot.ini
# Localizacao desligada por padrao (interface leve/privacidade): o
# 00-devuan-mobile do overlay grava enabled=false. Para usar Mapas/GPS:
# enabled=true no dconf + descomentar gnss-bridged em devuan-mobile-msm.
update-rc.d devuan-mobile-phosh defaults
update-rc.d devuan-mobile-msm defaults
update-rc.d devuan-mobile-resize defaults
# O greetd/agreety nao e usado (a sessao Phosh sobe pelo init proprio); sem
# desabilitar, ele sobe um getty extra no VT7 (~11 MB de RAM).
update-rc.d greetd disable >/dev/null 2>&1 || true
# Locale pt-BR (interface do Phosh/apps em portugues; teclado ABNT2 e fuso
# America/Sao_Paulo tambem vem do overlay/dconf).
sed -i 's/^# *pt_BR.UTF-8 UTF-8/pt_BR.UTF-8 UTF-8/' /etc/locale.gen 2>/dev/null || true
locale-gen pt_BR.UTF-8 >/dev/null 2>&1 || true
update-locale LANG=pt_BR.UTF-8 2>/dev/null || true
# Padroes do aparelho via dconf (idle-delay 60 s; tela apaga/tranca e o
# autosuspend suspende depois). O perfil e local.d vem no overlay.
dconf update
# Flatpak/Flathub: base instalada SEM apps (compatibilidade para o usuario
# instalar depois o que quiser; nenhum app/runtime vem pre-instalado).
if command -v flatpak >/dev/null 2>&1; then
    flatpak remote-add --if-not-exists flathub \
        https://flathub.org/repo/flathub.flatpakrepo >/dev/null 2>&1 || true
fi
# Interface leve: sem o portal de screencast wlr (processo de ~58 MB ocioso) e
# sem ativar Contas Online/goa-daemon (~24 MB) por padrao. Sao opcionais:
# para recuperar, renomeie os arquivos .disabled de volta.
rm -f /usr/share/xdg-desktop-portal/portals/wlr.portal
for svc in org.gnome.OnlineAccounts.service org.gtk.vfs.GoaVolumeMonitor.service; do
    if [ -f "/usr/share/dbus-1/services/$svc" ]; then
        mv "/usr/share/dbus-1/services/$svc" "/usr/share/dbus-1/services/$svc.disabled"
    fi
done
# GeoClue: usar o NMEA do gnss-bridged (QMI LOC via QRTR) como fonte de posicao
sed -i 's|^# nmea-socket=.*|nmea-socket=/run/gnss-bridged/nmea.sock|' /etc/geoclue/geoclue.conf
sed -i '/^\[modem-gps\]/,/^\[/ s/^enable=true/enable=false/' /etc/geoclue/geoclue.conf 2>/dev/null || true
# O áudio é configurado pelo UCM/PipeWire; evita restaurar um asound.state antigo
# (que religava switches do WCD937x fora de hora, ex.: EAR + HPHL juntos).
update-rc.d alsa-utils disable >/dev/null 2>&1 || true
rm -f /var/lib/alsa/asound.state
# O RTC do PMIC nao guarda a hora (o SPMI bloqueia a escrita no RTC com
# EPERM): quem restaura a hora e o fake-hwclock e o hwclock.sh leria o RTC
# zerado (1970), entao fica desabilitado.
update-rc.d hwclock.sh disable >/dev/null 2>&1 || true
rm -f /etc/adjtime
ldconfig
EOS

log "Limpando (APT, logs, temporários)"
chroot "$ROOTFS" /bin/bash -eu <<'EOS'
export DEBIAN_FRONTEND=noninteractive
apt-get clean
rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/*.deb
rm -rf /tmp/* /tmp/.[!.]* /var/tmp/* /root/.bash_history /home/devuan/.bash_history 2>/dev/null || true
: > /var/log/alternatives.log 2>/dev/null || true
find /var/log -type f -name '*.log' -exec truncate -s 0 {} + 2>/dev/null || true
EOS
printf 'nameserver 1.1.1.1\nnameserver 9.9.9.9\n' > "$ROOTFS/etc/resolv.conf"
cleanup

log "Empacotando rootfs"
( cd "$ROOTFS" && tar --numeric-owner --sort=name -I 'zstd -T0 -6' -cf "$OUT_ZST" . )
if [ "${SKIP_GZ:-0}" != "1" ]; then
    ( cd "$ROOTFS" && tar --numeric-owner --sort=name -I 'pigz -6' -cf "$OUT_GZ" . )
fi
( cd "$BUILD" && sha256sum devuan-mobile-cebu-rootfs.tar.* > SHA256SUMS )

log "Pronto"
if [ "${SKIP_GZ:-0}" != "1" ]; then
    ls -lh "$OUT_ZST" "$OUT_GZ" "$BUILD/SHA256SUMS" "$PKGLIST"
else
    ls -lh "$OUT_ZST" "$BUILD/SHA256SUMS" "$PKGLIST"
fi
du -sh "$ROOTFS"
