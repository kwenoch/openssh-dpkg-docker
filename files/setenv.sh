#!/usr/bin/env bash

export DEBIAN_FRONTEND="noninteractive"
export PERL_MM_USE_DEFAULT=1

export OS_ID="$(. /etc/os-release && echo ${ID})"
export OS_VERSION_ID="$(. /etc/os-release && echo ${VERSION_ID})"
export OS_VERSION_CODENAME="$(. /etc/os-release && echo ${VERSION_CODENAME})"

[ -z "${DEB_REPO}" ] && export DEB_REPO="http://deb.debian.org/debian"
[ -z "${GIT_REPO}" ] && export GIT_REPO="https://salsa.debian.org/ssh-team/openssh.git"

export DEB_BUILD_OPTIONS="noddebs nocheck"
export DEB_BUILD_PROFILES="noudeb pkg.openssh.nognome"
