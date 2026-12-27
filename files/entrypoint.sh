#!/usr/bin/env bash

set -o errexit
set -o pipefail

## setenv
. /usr/bin/setdockerenv

## get up to date
apt update
apt upgrade -y

## prep openssh directories
cd "$(mktemp -d '/tmp/openssh-build-XXXX')"

## clone latest openssh from debian-salsa
git clone "${GIT_REPO}" ./build
cd ./build
rm -r -f ./.git

## delete lines for packages we dont have
if ! dpkg -s 'libwtmpdb-dev'; then
    sed -i '/libwtmpdb-dev/d' debian/control
    sed -i '/with-wtmpdb/d' debian/rules
fi
if ! dpkg -s 'libcrypt-dev' >/dev/null 2>&1; then
    sed -i '/libcrypt-dev/d' debian/control
    sed -i '/with-libcrypt-dev/d' debian/rules
fi

## divine other packages we do or dont have
export DH_RUNIT_BD="$(grep -oP 'dh-runit \([^)]*\)' debian/control | head -n1 || true)"
[[ -z ${DH_RUNIT_BD} ]] && unset DH_RUNIT_BD
export LIBFIDO2_VER="$(dpkg-query -f '${Version}' -W libfido2-dev || true)"
[[ -z ${LIBFIDO2_VER} ]] && export LIBFIDO2_VER='0.0.0'
export INIT_SYSTEM_HELPERS_VER="$(dpkg-query -f '${Version}' -W init-system-helpers || true)"
[[ -z ${INIT_SYSTEM_HELPERS_VER} ]] && export INIT_SYSTEM_HELPERS_VER='0.0.0'
export SYSTEMD_VER="$(apt-cache policy systemd 2>/dev/null | awk '/Candidate:/{v=$2} END{print v}')"
[[ -z ${SYSTEMD_VER} ]] && export SYSTEMD_VER='0'

## install dh-runit so our checkbuilddeps works
## then remove runit if our distro doesnt have it
apt install -y dh-runit || true
if [[ -n "${DH_RUNIT_BD}" ]] && ! dpkg-checkbuilddeps -d "${DH_RUNIT_BD}"; then
    sed -i 's|dh $@ --with=runit|dh $@|' debian/rules
    sed -i '/^override_dh_runit:/,+1d' debian/rules
    sed -i '/dh-runit/d' debian/control
    sed -i '/${runit:Breaks}/d' debian/control
    rm -f debian/openssh-server.runit
fi

## more package checks, this time compare versions and remove if too old
if dpkg --compare-versions "${LIBFIDO2_VER}" lt '1.5.0'; then
    sed -i '/libfido2-dev/d' debian/control
    sed -i "s|with-security-key-builtin|disable-security-key|" debian/rules
fi
if dpkg --compare-versions "${INIT_SYSTEM_HELPERS_VER}" lt '1.66'; then
    sed -i '/init-system-helpers/s|1.66|1.50|' debian/control
fi
if dpkg --compare-versions "${SYSTEMD_VER}" lt '244~'; then
    sed -i -E 's/^(u [^ ]+) -:[^ ]+ /\1 - /' debian/*.sysusers
fi

## older distros didnt have unified lib dirs, correct for that
if [ ! -L '/lib' ]; then
    sed -i 's|usr/lib/systemd/system|lib/systemd/system|g' debian/*.install
fi

## check out build-dep from control is now correct, bail if not
apt build-dep -y ./ || true
if ! dpkg-checkbuilddeps; then
    echo "E: failed to install build-dep for $(pwd)"
	exit 1
fi

## add current distro to pkg name
export OS_ID_SHORT="${OS_ID}"
[[ "${OS_ID}" == "debian" ]] && export OS_ID_SHORT="deb"
sed -i "1s|)|~${OS_ID_SHORT}${OS_VERSION_ID})|" debian/changelog

# disable openssh-tests
sed -i "/^%:/iBUILD_PACKAGES += -Nopenssh-tests\n" debian/rules
sed -i '/chmod +x debian\/openssh-tests/ { /|| true/! s/$/ || true/ }' debian/rules

## build
dpkg-buildpackage --no-sign -rfakeroot -b

## store
mv -f ../*.deb /openssh || echo "No deb packages created!"

## test
cd /openssh
apt install -f -y ./*.deb
sshd -T

exit 0
