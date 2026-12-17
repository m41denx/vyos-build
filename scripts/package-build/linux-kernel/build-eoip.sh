#!/bin/sh
set -e
CWD=$(pwd)
KERNEL_VAR_FILE=${CWD}/kernel-vars
. ${CWD}/common.sh

SRC=${CWD}/eoip
if [ ! -d ${SRC} ]; then
    echo "eoip source not found"
    exit 1
fi

if [ ! -f ${KERNEL_VAR_FILE} ]; then
    echo "Kernel variable file '${KERNEL_VAR_FILE}' does not exist, run ./build-kernel.sh first"
    exit 1
fi

. ${KERNEL_VAR_FILE}

cd ${SRC}
if [ -d .git ]; then
    git reset --hard HEAD
    git clean --force -d -x
fi

# Remove upstream DKMS debian packaging so we can build a VyOS kernel-matched deb
rm -rf debian

PACKAGE_NAME=vyos-eoip
PACKAGE_VERSION=$(debian_version "$(./version.sh 2>/dev/null || git describe --tags --always | sed s/^v//)")

debmake -n -y -p ${PACKAGE_NAME} -u ${PACKAGE_VERSION} \
    -e maintainers@vyos.net -f "VyOS Package Maintainers"

echo "misc:Depends=linux-image-${KERNEL_VERSION}${KERNEL_SUFFIX}" > debian/${PACKAGE_NAME}.substvars

cat << EOF > debian/control
Source: ${PACKAGE_NAME}
Section: kernel
Priority: optional
Maintainer: VyOS Package Maintainers <maintainers@vyos.net>
Build-Depends: debhelper-compat (= 13)
Standards-Version: 4.5.1
Rules-Requires-Root: no

Package: ${PACKAGE_NAME}
Architecture: any
Depends: \${shlibs:Depends}, \${misc:Depends}
Description: MikroTik-compatible EoIP / EoIPv6 kernel modules and CLI tool
 Out-of-tree Linux kernel modules (eoip.ko and eoipv6.ko) implementing
 MikroTik RouterOS-compatible Ethernet over IP tunneling with keepalive
 carrier tracking, together with the eoip management utility.
EOF

cat << EOF > debian/rules
#!/usr/bin/make -f
export KERNEL_DIR := ${KERNEL_DIR}
PACKAGE_BUILD_DIR := debian/${PACKAGE_NAME}
KVER := ${KERNEL_VERSION}${KERNEL_SUFFIX}

%:
	dh \$@

override_dh_clean:
	dh_clean --exclude=debian/${PACKAGE_NAME}.substvars

override_dh_prep:
	dh_prep --exclude=debian/${PACKAGE_NAME}.substvars

override_dh_auto_clean:
	@true

override_dh_auto_build:
	make KDIR=\${KERNEL_DIR} NO_FLTO=1 all

override_dh_auto_install:
	install -D -m 0755 eoip \${PACKAGE_BUILD_DIR}/usr/sbin/eoip
	install -D -m 0644 eoip.8 \${PACKAGE_BUILD_DIR}/usr/share/man/man8/eoip.8
	install -D -m 0644 unified/eoip.ko \${PACKAGE_BUILD_DIR}/lib/modules/\${KVER}/extra/eoip.ko
	if [ -f unified/eoipv6.ko ]; then \
		install -D -m 0644 unified/eoipv6.ko \${PACKAGE_BUILD_DIR}/lib/modules/\${KVER}/extra/eoipv6.ko; \
	fi
	\${KERNEL_DIR}/../sign-modules.sh \${PACKAGE_BUILD_DIR}/lib
EOF

debuild
