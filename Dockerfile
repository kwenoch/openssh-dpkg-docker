ARG DIST=debian
ARG CODENAME=trixie

FROM openssh-dpkg-docker AS initial

FROM ${DIST}:${CODENAME}

ARG TARGETARCH

COPY files/entrypoint.sh /
COPY files/setenv.sh /usr/bin/setdockerenv

RUN set -o xtrace && \
    . /usr/bin/setdockerenv && \
    sed -i 's/Types: deb$/Types:deb deb-src/g' "/etc/apt/sources.list.d/${OS_ID}.sources" && \
    apt update -y && \
    apt upgrade -y && \
    apt install -y \
        autoconf \
        bash-completion \
        build-essential \
        curl \
        debhelper \
        debian-archive-keyring \
        devscripts \
        dh-make \
        dpkg-dev \
        fakeroot \
        file \
        git \
        git-buildpackage \
        openssl \
        pbuilder \
        pkgconf \
        quilt \
        xz-utils && \
    export DEBHELPER_SID_PKG="$(curl -f -s -S -L ${DEB_REPO}/pool/main/d/debhelper/ | grep -oP 'debhelper_\K[0-9]+\.[0-9]+(?:~bpo[0-9]+(?:\+[0-9]+)?)?' | sort -V | tail -n 1)" && \
    cd "$(mktemp -d /tmp/debhelper-deb-XXXX)" && \
    curl -f -s -S -L -O "${DEB_REPO}/pool/main/d/debhelper/debhelper_${DEBHELPER_SID_PKG}_all.deb" && \
    curl -f -s -S -L -O "${DEB_REPO}/pool/main/d/debhelper/libdebhelper-perl_${DEBHELPER_SID_PKG}_all.deb" && \
    apt install -f -y "./debhelper_${DEBHELPER_SID_PKG}_all.deb" "./libdebhelper-perl_${DEBHELPER_SID_PKG}_all.deb" && \
    rm -rf "/var/lib/apt/lists/*" && \
    mkdir -p "/openssh"

ENV TARGETARCH="${TARGETARCH}"

CMD ["/entrypoint.sh"]
