# Sensores do Moto G9 Power (cebu) — SSC no ADSP (28/12/2026)

Estado: **acelerômetro, luz ambiente e proximidade funcionando** pelo Snapdragon
Sensor Core (SSC) que roda no ADSP, expostos ao sistema pelo `iio-sensor-proxy`
via D-Bus (`net.hadess.SensorProxy`). Bússola/magnetômetro não aparece neste
aparelho (`ssccli --sensor magnetometer`/`compass` → `UNKNOWN`).

Evidência (via SSH Wi-Fi):

- `ssccli --sensor accelerometer --timeout 3` → `X≈0.2 Y≈0.1 Z≈10.1 m/s²`;
- `ssccli --sensor light` → `460 Lux`;
- `ssccli --sensor proximity` → `NEAR`;
- `monitor-sensor` (iio-sensor-proxy 3.9 com libssc) → `Has accelerometer`,
  `Has ambient light sensor`, `Has proximity sensor`, eventos `Tilt changed:
  face-up`, `Light changed: 460`, `Proximity value changed: 1`.

## Pilha (tudo em `extra/motorola-cebu/`)

1. **`hexagonrpcd`** (fork [FadyAckad/hexagonrpc, branch `sp11-sensors`](https://github.com/FadyAckad/hexagonrpc))
   em `/usr/bin/hexagonrpcd` + `libhexagonrpc.so.0.5`: servidor FastRPC reverso
   que atende os pedidos de arquivo do ADSP/SSC. O fork implementa
   `fwrite`/`ftruncate`/`rename`, necessários para o SSC gravar o registro de
   sensores (`temp.json` → rename). Sem isso o ADSP crasha em
   `SNS_REG_INIT: sns_registry_sensor.c:94` (`SNS_RC_SUCCESS == rc`).
   O fork mapeia `/persist/sensors/registry` para `<prefix>/sensors/persist/`
   **quando existe `<prefix>/sensors/persist/registry/`** (por isso o registro
   fica em `sensors/persist/registry/`, e não em `sensors/registry/`).
2. **`libssc` 0.4.4** (codeberg.org/DylanVanAssche/libssc) em
   `/usr/lib/aarch64-linux-gnu/libssc.so.2`: cliente QMI/QRTR do SSC.
3. **`iio-sensor-proxy` 3.9** (gitlab.freedesktop.org/hadess/iio-sensor-proxy)
   compilado com `-Dssc-support=enabled`, instalado em `/usr/libexec/iio-sensor-proxy`,
   substituindo o binário do pacote Debian (que não tem SSC). A regra udev
   original só marca `ssc-light ssc-compass` para `/dev/fastrpc-adsp*`; o
   override em `etc/udev/rules.d/80-iio-sensor-proxy.rules` adiciona
   `ssc-accel ssc-proximity`.
4. **`ssccli` e `monitor-sensor`** em `/usr/bin` para diagnóstico.
5. **Dados do SSC** em `/usr/share/qcom/sm6115/Motorola/cebu/` (prefixo `-R`):
   - `sensors/config/*.json` — 52 configs do `vendor/etc/sensors/config` do
     estoque (baixadas de `TheMuppets/proprietary_vendor_motorola_cebu`);
   - `sensors/sns_reg.conf` — cópia do `vendor/etc/sensors/sns_reg_config`;
   - `sensors/persist/registry/` — 221 arquivos do registro copiados da
     partição `persist` do aparelho (`/mnt/persist/sensors/registry/registry`);
   - `sensors/persist/{hw_device,hw_rev,hw_revision}` (`cebu`, `0xC000`, `PVT`)
     e `socinfo/{hw_platform=IDP,soc_id=417,platform_version=1.0,...}` — o
     `sns_reg_config` lê esses arquivos; os configs `bengal_*.json` casam com
     `hw_platform=IDP` e `soc_id` 417/420/444/445.
6. **Launcher**: `usr/local/bin/devuan-mobile-sensors-start.sh`, chamado em
   segundo plano por `/etc/init.d/devuan-mobile-msm` depois de subir o ADSP,
   espera o serviço `Snapdragon Sensor Core` no `qrtr-lookup` e sobe (com
   respawn) dois `hexagonrpcd` (`-f /dev/fastrpc-adsp -d adsp` e `... -s`) e o
   `iio-sensor-proxy`. Logs em `/var/log/hexagonrpcd-*.log` e
   `/var/log/iio-sensor-proxy.log`.

## Como foi compilado

Chroot Devuan Excalibur arm64 (debootstrap via `devuan-mobile-builder`) com:
`build-essential meson ninja-build pkg-config libglib2.0-dev libqmi-glib-dev
libprotobuf-c-dev protobuf-c-compiler protobuf-compiler gobject-introspection
libgirepository1.0-dev libgudev-1.0-dev libpolkit-gobject-1-dev python3-dev
libudev-dev libsystemd-dev`, e então:

```sh
# hexagonrpc (fork com escrita no registro)
meson setup build --prefix=/usr --libdir=lib/aarch64-linux-gnu
ninja -C build && meson install -C build
# libssc
meson setup build --prefix=/usr --libdir=lib/aarch64-linux-gnu
ninja -C build && meson install -C build
# iio-sensor-proxy com SSC
meson setup build --prefix=/usr -Dssc-support=enabled -Dtests=false \
  -Dudevrulesdir=/usr/lib/udev/rules.d -Dsystemdsystemunitdir=/usr/lib/systemd/system
ninja -C build && meson install -C build
```

Os binários/libs resultantes foram copiados para o overlay
`extra/motorola-cebu/usr/...` (junto com o resto do stack). O `build-rootfs.sh`
faz `chown -R root:root` do prefixo SSC e roda `ldconfig` no chroot.

## Pendências / próximos passos

- **Corrida no boot (corrigida em 29/12)**: o `iio-sensor-proxy` enumera os
  sensores do SSC uma única vez ao iniciar; se subisse antes de a proximidade
  ficar pronta, anunciava `No proximity sensor` até o próximo restart. O
  `devuan-mobile-sensors-start.sh` agora espera o
  `ssccli --sensor proximity --timeout 2` devolver `measurement` antes de
  iniciar o `iio-sensor-proxy`; no boot pós-kernel os três sensores aparecem.
- **Matriz de montagem**: o firmware devolve matriz toda zero; o
  iio-sensor-proxy cai na identidade (aviso `Mount matrix ... all 0`). A regra
  udev do `fastrpc-adsp` aplica `ACCEL_MOUNT_MATRIX="-1, 0, 0; 0, -1, 0; 0, 0, 1"`
  (sensor girado 180°); conferir a rotação automática com o aparelho na mão.
- O magnetômetro/bússola não é exposto (`UNKNOWN`); o registro tem arquivos
  `ak0991x`, mas o sensor não foi detectado pelo SSC (talvez ausente neste
  aparelho).
- O `iio-sensor-proxy` do Debian é sobrescrito no overlay; ao atualizar o
  pacote no rootfs, o overlay continua vencendo (aplicado depois do apt).
- Luz/proximidade já servem para brilho automático e desligar a tela em
  chamadas (Phosh/gnome-calls).
