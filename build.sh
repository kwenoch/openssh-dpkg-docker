#!/usr/bin/env bash

SCRIPT_DIR="$(cd "$( dirname "${BASH_SOURCE[0]}" )" &> /dev/null && pwd)" # get current script dir portibly
cd "${SCRIPT_DIR}"

if [[ ! -f ".env" ]]; then
    echo -ne "[ERR]\tCouldn't find .env file. cd to the working directory, and run:\n"
    echo -ne "[ERR]\tcp env/defaults.env .env\n"
    echo -ne "[ERR]\tEdit the file, save, and then rerun this script\n"
    exit 1
fi

. ./.env

[[ -z "${DIST}" ]] && export DIST="debian"
[[ -z "${CODENAME}" ]] && export CODENAME="trixie"
[[ -z "${OPENSSH_DPKG_DOCKER_VERSION}" ]] && export OPENSSH_DPKG_DOCKER_VERSION="${CODENAME}"

if [[ -z "${DOCKER_REGISTRY}" ]]; then
    echo -ne "[ERR]\tDOCKER_REGISTRY unset, please add it to your .env\n"
    exit 1
fi
if [[ -z "${DOCKER_USERNAME}" ]]; then
    echo -ne "[ERR]\tDOCKER_USERNAME unset, please add it to your .env\n"
    exit 1
fi
if [[ -z "${DOCKER_PROJECT}" ]]; then
    echo -ne "[ERR]\tDOCKER_PROJECT unset, please add it to your .env\n"
    exit 1
fi

TAG="${DOCKER_REGISTRY}/${DOCKER_USERNAME}/${DOCKER_PROJECT}:${OPENSSH_DPKG_DOCKER_VERSION}"
PLATFORM="linux/amd64,linux/arm64"

echo -ne "[INFO]\tBuilding for ${DIST}:${CODENAME} on ${PLATFORM}\n"
cd "${SCRIPT_DIR}"

docker buildx build \
    --platform ${PLATFORM} \
    --build-arg "DIST=${DIST}" \
    --build-arg "CODENAME=${CODENAME}" \
    -t ${TAG} . || exit 1
echo -ne "[INFO]\tSuccess! Tagged as ${TAG}\n"

echo -ne "[INFO]\tPushing tag ${TAG}\n"
docker push ${TAG} || exit 1
echo -ne "[INFO]\tSuccess! Pushed ${TAG}\n"
