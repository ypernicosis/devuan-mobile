# Ambiente de build do Devuan Mobile (arm64)
# Usa userland arm64 nativo (Ubuntu) dentro do Docker como host do debootstrap,
# e então cria um rootfs Devuan Excalibur arm64 puro (sem systemd).
FROM --platform=linux/arm64 ubuntu:26.04

ENV DEBIAN_FRONTEND=noninteractive
ARG DEVUAN_MIRROR=https://packages.devuan.org/merged

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates wget xz-utils gnupg gpgv file cpio gzip pigz tar zstd \
      fakeroot e2fsprogs android-sdk-libsparse-utils \
      device-tree-compiler bc bison flex libssl-dev build-essential \
      python3 python3-pip kmod git patch rsync unzip zip sudo \
      debian-archive-keyring libdistro-info-perl distro-info \
 && rm -rf /var/lib/apt/lists/*

# debootstrap do Devuan (com suporte a script "devuan"/"ceres") + keyring atualizado.
# O keyring do pacote devuan-keyring 2025.08.09 não contém a chave de release do
# Excalibur (B3982868D104092C); usamos o devuan-archive-keyring.gpg oficial.
COPY mobile/docker/devuan-archive-keyring.gpg /usr/share/keyrings/devuan-archive-keyring.gpg
RUN mkdir -p /tmp/devuan-debs && cd /tmp/devuan-debs \
 && wget -q "${DEVUAN_MIRROR}/pool/DEVUAN/main/d/debootstrap/debootstrap_1.0.141devuan1_all.deb" \
 && wget -q "${DEVUAN_MIRROR}/pool/DEVUAN/main/d/devuan-keyring/devuan-keyring_2025.08.09_all.deb" \
 && dpkg -i devuan-keyring_*.deb \
 && dpkg -i debootstrap_*.deb || apt-get -f install -y \
 && rm -rf /tmp/devuan-debs \
 && ls -l /usr/share/debootstrap/scripts/excalibur

WORKDIR /build
