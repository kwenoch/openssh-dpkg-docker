#!/usr/bin/env bash

export DEBIAN_FRONTEND="noninteractive"
export PERL_MM_USE_DEFAULT=1

[ -z "${STATIC_OPENSSL}" ] && unset STATIC_OPENSSL
[ -z "${N_JOBS}" ] && export N_JOBS="$(nproc 2>/dev/null || echo 4)"

export OS_ID="$(. /etc/os-release && echo ${ID})"
export OS_VERSION_ID="$(. /etc/os-release && echo ${VERSION_ID})"
export OS_VERSION_CODENAME="$(. /etc/os-release && echo ${VERSION_CODENAME})"

[ -z "${DEB_REPO}" ] && export DEB_REPO="http://deb.debian.org/debian"
export DEB_BUILD_OPTIONS="noddebs nocheck"
export DEB_BUILD_PROFILES="noudeb pkg.openssh.nognome"

[ -z "${OPENSSH_GIT_REPO}" ] && export OPENSSH_GIT_REPO="https://salsa.debian.org/ssh-team/openssh.git"
[ -z "${OPENSSH_GIT_BRANCH}" ] && export OPENSSH_GIT_BRANCH="master"
[ -z "${OPENSSL_GIT_REPO}" ] && export OPENSSL_GIT_REPO="https://salsa.debian.org/debian/openssl.git"
[ -z "${OPENSSL_GIT_BRANCH}" ] && export OPENSSL_GIT_BRANCH="debian/unstable"
