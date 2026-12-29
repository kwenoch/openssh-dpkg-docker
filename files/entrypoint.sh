#!/usr/bin/env bash

set -o errexit
set -o pipefail

## setenv
. /usr/bin/setdockerenv

## get up to date
apt update
apt upgrade -y

## prep openssh and openssl directories
export OPENSSH_DIR="$(mktemp -d '/tmp/openssh-build-XXXX')"
export OPENSSL_DIR="$(mktemp -d '/tmp/openssl-build-XXXX')"

## clone latest openssh and openssl from debian-salsa
git clone --depth 3 --single-branch --branch "${OPENSSH_GIT_BRANCH}" "${OPENSSH_GIT_REPO}" "${OPENSSH_DIR}/src"
rm -r -f "${OPENSSH_DIR}/src/.git"
git clone --depth 3 --single-branch --branch "${OPENSSL_GIT_BRANCH}" "${OPENSSL_GIT_REPO}" "${OPENSSL_DIR}/src"
rm -r -f "${OPENSSL_DIR}/src/.git"

## work on openssl
cd "${OPENSSL_DIR}/src"

## divine our openssl version
export OPENSSL_VER="$(dpkg-query -f '${Version}' -W openssl || true)"
[[ -z ${OPENSSL_VER} ]] && export OPENSSL_VER='0.0.0'

OPENSSL_UPSTREAM_MAJOR="$(. ./VERSION.dat && echo $MAJOR)"
OPENSSL_UPSTREAM_MINOR="$(. ./VERSION.dat && echo $MINOR)"
OPENSSL_UPSTREAM_PATCH="$(. ./VERSION.dat && echo $PATCH)"
export OPENSSL_UPSTREAM_VER="${OPENSSL_UPSTREAM_MAJOR}.${OPENSSL_UPSTREAM_MINOR}.${OPENSSL_UPSTREAM_PATCH}"

## set STATIC_OPENSSL if we are behind, we need to be cutting-edge
## unless the operator has specifically asked for no static linking
if [[ ${STATIC_OPENSSL} != 0 ]] && dpkg --compare-versions "${OPENSSL_VER}" lt "${OPENSSL_UPSTREAM_VER}"; then
    export STATIC_OPENSSL=1
fi

## so, are we building openssl?
if [[ ${STATIC_OPENSSL} == 1 ]]; then
    ## check out build-dep from control is correct, bail if not
    apt build-dep -y ./ || true
    if ! dpkg-checkbuilddeps; then
        echo "E: failed to install build-dep for $(pwd)"
        exit 1
    fi

    export DPKG_CFLAGS="$(dpkg-buildflags --get CFLAGS)"
    export DPKG_CPPFLAGS="$(dpkg-buildflags --get CPPFLAGS)"
    export DPKG_LDFLAGS="$(dpkg-buildflags --get LDFLAGS)"

    env CFLAGS="$DPKG_CFLAGS" CPPFLAGS="$DPKG_CPPFLAGS" LDFLAGS="$DPKG_LDFLAGS" \
        ./config --prefix="${OPENSSL_DIR}" --openssldir="${OPENSSL_DIR}" no-shared no-tests no-dgram -fPIC

    make -j${N_JOBS}
    make install_sw
fi

## work on openssh
cd "${OPENSSH_DIR}/src"

## configure for static openssl linking
if [[ ${STATIC_OPENSSL} == 1 ]]; then
    sed -i "s|-lcrypto|${OPENSSL_DIR}/lib/libcrypto.a -lz -ldl -pthread|g" configure configure.ac

    sed -i '/libssl-dev/d' debian/control
    sed -i "/^confflags += --with-ssl-engine/aconfflags += --with-ssl-dir=${OPENSSL_DIR}" debian/rules
    sed -i "/^confflags += --with-ssl-dir/aconfflags_udeb += --with-ssl-dir=${OPENSSL_DIR}" debian/rules
    sed -i '/confflags += --with-ssl-engine/d' debian/rules
    sed -i "/^override_dh_auto_configure-arch:/iDEB_CONFIGURE_SCRIPT_ENV += LD_LIBRARY_PATH=${OPENSSL_DIR}" debian/rules
fi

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
sed -i '1s/(1/(2/' debian/changelog
if [[ ${STATIC_OPENSSL} == 1 ]]; then
    sed "1s/)/+${OS_ID_SHORT}${OS_VERSION_ID}+openssl${OPENSSL_UPSTREAM_VER}~static1)/" debian/changelog
else
    sed "1s/)/+${OS_ID_SHORT}${OS_VERSION_ID}+openssl${OPENSSL_VER}~dyn1)/" debian/changelog
fi

# disable openssh-tests
sed -i "/^%:/iBUILD_PACKAGES += -Nopenssh-tests\n" debian/rules
sed -i '/chmod +x debian\/openssh-tests/ { /|| true/! s/$/ || true/ }' debian/rules

## build
env CFLAGS="$DPKG_CFLAGS" CPPFLAGS="$DPKG_CPPFLAGS" LDFLAGS="$DPKG_LDFLAGS" \
    dpkg-buildpackage --no-sign -rfakeroot -b

## store
mv -f ../*.deb /openssh || echo "No deb packages created!"

## test
cd /openssh
apt install -f -y ./*.deb
sshd -T
ssh -V

rm -r -f /var/lib/apt/lists/*
exit 0
