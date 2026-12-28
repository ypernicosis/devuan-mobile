#!/usr/bin/env zsh
# Copyright (c) 2016-2021 Ivan J. <parazyd@dyne.org>
# arm-sdk is written and maintained by Ivan J. <parazyd@dyne.org>
#
# This file is part of arm-sdk (fork: devuan-mobile)
#
# This source code is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This software is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this source code. If not, see <http://www.gnu.org/licenses/>.
#
# ---------------------------------------------------------------------------
# motorola-cebu: Motorola Moto G9 Power (XT2091-4, SM6115 "bengal", arm64)
#
# Perfil do fork Devuan Mobile. O rootfs com Phosh é construído por
# `mobile/build.sh` (Docker arm64 + debootstrap). Este board script cobre a
# parte de kernel/boot no estilo do arm-sdk.
#
# ESTADO DO KERNEL MAINLINE (27/12/2026) - EXPERIMENTAL:
#   - A série mainline de Val Packett (github.com/valpackett/linux-qclaptops,
#     branch uwu-next) adiciona sm6115-motorola-cebu-tianma.dtb para a variante
#     Tianma: painel Novatek NT36525B ("tianma,nt36525b-cebu") + touchscreen
#     Novatek NT36525B via SPI (driver novatek-nvt-ts).
#   - A unidade alvo deste perfil tem painel DSBJ FocalTech FT8006S
#     (cmdline Android: qcom,mdss_dsi_ft8006s_dsbj_video) e touchscreen
#     FocalTech fts_ts em /dev/input/event2 (SPI spi0.0). Ainda não há driver
#     mainline para essa variante: o boot.img gerado aqui serve para a variante
#     Tianma e NÃO deve ser gravado em aparelhos FT8006S sem o port do painel.
#   - Especificações do Moto G9 Power: 720x1640, 4 GB RAM, 128 GB, A/B dynamic
#     partitions (boot_a/b = 96 MiB, sem vendor_boot), super ~9.1 GiB.
#
# PATCHES MAINLINE (kernel/cebu-dsbj/ + mobile/scripts/build-kernel.sh):
#   - 0001 dt-bindings do painel FocalTech FT8006S (DSBJ)
#   - 0002 driver DRM panel-focaltech-ft8006s (sequência de init de 114 comandos
#     extraída da DTSI downstream dsi-panel-moto-ft8006s-dsbj-hdplus-video.dtsi)
#   - 0003 DTS sm6115-motorola-cebu-dsbj (painel + nó SPI do touch)
#   - 0004 driver SPI focaltech-ft8006s-ts (baixa o firmware
#     focaltech_ts_fw_dsbj.bin para a PRAM; extraído do /vendor/firmware do aparelho)
#   A configuração usada é boards/kernel-configs/cebu.fragment sobre `make defconfig`.
#
# Cabeçalho do boot.img original (boot_b stock, LineageOS 23, 31/01/2026):
#   header_version=2  page_size=4096  os_version=16.0.0  os_patch_level=2026-01
#   kernel_addr=0x00008000  ramdisk_addr=0x01000000  tags_addr=0x00000100
#   second_addr=0  dtb_addr=0x01f00000  header_size=1660
#   kernel_size=0x1e3e818  ramdisk_size=0x1a2ec3  dtb_size=0x4e11f
# ---------------------------------------------------------------------------

vars+=(device_name arch size parted_type parted_boot parted_root bootfs inittab)
vars+=(gitkernel gitbranch)
arrs+=(custmodules extra_packages)

device_name="motorola-cebu"
arch="arm64"
size=4096
inittab=("T0:23:respawn:/sbin/agetty -L ttyMSM0 115200n8 vt100")

parted_type="gpt"
bootfs="ext4"
rootfs="ext4"
gpt_boot="boot ext4 1MiB 257MiB"
gpt_root="root ext4 257MiB 100%"

# Pacotes extras específicos do aparelho (rootfs completo: mobile/packages/*.list)
extra_packages+=(firmware-qcom-soc firmware-misc-nonfree)
custmodules=()

# Kernel mainline com DTS do Moto G9 Power (variante Tianma; ver aviso acima)
gitkernel="https://github.com/valpackett/linux-qclaptops"
gitbranch="uwu-next"

prebuild() {
	fn prebuild
	req=(device_name)
	ckreq || return 1

	notice "executando prebuild de $device_name"
	mkdir -p "$R/tmp/kernels/$device_name"
}

build_kernel_arm64() {
	fn build_kernel_arm64
	req=(R arch device_name gitkernel gitbranch MAKEOPTS strapdir)
	ckreq || return 1

	notice "compilando kernel $arch para $device_name"

	prebuild || { zerr; return 1; }
	get-kernel-sources || { zerr; return 1; }

	pushd "$R/tmp/kernels/$device_name/${device_name}-linux" || { zerr; return 1; }

		# Defconfig arm64 genérico + fragmento em boards/kernel-configs/cebu.fragment
		# (quando presente). Ajuste conforme o suporte mainline evoluir.
		make $MAKEOPTS ARCH=arm64 CROSS_COMPILE=$compiler defconfig || { zerr; return 1; }
		if [[ -f "$R/boards/kernel-configs/cebu.fragment" ]]; then
			scripts/kconfig/merge_config.sh -m .config "$R/boards/kernel-configs/cebu.fragment"
			make $MAKEOPTS ARCH=arm64 CROSS_COMPILE=$compiler olddefconfig || { zerr; return 1; }
		fi

		make $MAKEOPTS ARCH=arm64 CROSS_COMPILE=$compiler \
			Image Image.gz modules qcom/sm6115-motorola-cebu-dsbj.dtb || { zerr; return 1; }

		sudo -E PATH="$PATH" make $MAKEOPTS ARCH=arm64 CROSS_COMPILE=$compiler \
			INSTALL_MOD_PATH="$strapdir" modules_install || { zerr; return 1; }
	popd

	postbuild || { zerr; return 1; }
}

postbuild() {
	fn postbuild
	req=(device_name strapdir rootfs R)
	ckreq || return 1

	notice "executando postbuild de $device_name"
	copy-root-overlay

	# initramfs mínimo (opcional): o rootfs completo vive em mobile/build.sh.
	mkdir -p "$R/dist"

	pushd "$R/tmp/kernels/$device_name/${device_name}-linux" || { zerr; return 1; }
		# Empacota boot.img no formato do Moto G9 Power (header v2, A/B).
		# Preferimos o empacotador em Python do fork (não exige mkbootimg do AOSP):
		#   mobile/scripts/mkbootimg-v2.py
		# ATENÇÃO: o DTB/driver de painel são da variante DSBJ FT8006S; o
		# driver de touch é experimental (ver kernel/cebu-dsbj/README.md).
		python3 "$R/mobile/scripts/mkbootimg-v2.py" \
			--kernel arch/arm64/boot/Image \
			--ramdisk "$R/dist/initramfs.cpio.gz" \
			--dtb arch/arm64/boot/dts/qcom/sm6115-motorola-cebu-dsbj.dtb \
			--base 0x00000000 \
			--kernel_offset 0x00008000 \
			--ramdisk_offset 0x01000000 \
			--second_offset 0x00000000 \
			--tags_offset 0x00000100 \
			--dtb_offset 0x01f00000 \
			--pagesize 4096 \
			--os_version 16.0.0 --os_patch_level 2026-01 \
			--cmdline "console=ttyMSM0,115200n8 earlycon=msm_geni_serial,0x4a90000 console=tty0 rootwait rw audit=0" \
			-o "$R/dist/motorola-cebu-boot.img" || { zerr; return 1; }
	popd
}
