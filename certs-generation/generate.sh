#!/bin/bash

# exit when any command fails
set -e

echo "------------------------------------------------------------"
echo "Generating certificates for the MQ queue manager and clients"
echo "------------------------------------------------------------"

# prefix to use for names of generated files
export PREFIX=uniformcluster

# get the hostname used by the OpenShift console, which we'll use as the basis for
#  addresses to generate certificates for
consolehost=$(oc get route console -n openshift-console -ojsonpath='{.spec.host}')
openshifthost=${consolehost#*.}
export SAN_DNS="*.$openshifthost"
export COMMON_NAME="*.${openshifthost#*.}"

# hard-coded attributes for certificates - change these to suit your project
export ORGANISATION=dalelane
export COUNTRY=GB
export LOCALITY=Hursley
export STATE=Hampshire

# build the docker image that will be used to generate certs
#  (this is more convenient than asking you to install all the
#   dependencies you will need on your development machine)

podman build -t cert-generator image

# prepare folder where certs will be made available on the host
rm -rf "$(pwd)/certs"
mkdir -p "$(pwd)/certs"

# run the certificate generator
#  The certs are copied out of the container with "cp" rather than by
#  mounting a host folder into it. On macOS, podman's VM can be denied
#  access to folders such as ~/Documents ("statfs ... operation not
#  permitted"), which breaks bind mounts but not "cp".
podman rm -f cert-generator-run > /dev/null 2>&1 || true
podman create \
  --name cert-generator-run \
  -w /certs \
  -e PREFIX=${PREFIX} \
  -e COMMON_NAME=${COMMON_NAME} \
  -e SAN_DNS=${SAN_DNS} \
  -e ORGANISATION=${ORGANISATION} \
  -e COUNTRY=${COUNTRY} \
  -e LOCALITY=${LOCALITY} \
  -e STATE=${STATE} \
  cert-generator \
  sh -c 'make -f /src/Makefile && openssl x509 -in ${PREFIX}-mq-server.crt -text -noout' \
  > /dev/null

# if the generator fails, make sure the container is still cleaned up
trap 'podman rm -f cert-generator-run > /dev/null 2>&1 || true' EXIT

podman start --attach cert-generator-run
podman cp cert-generator-run:/certs/. "$(pwd)/certs"


echo "----------------------------------------------------------------------"
echo "Certificates have been generated in ./certs-generation/certs"
echo "----------------------------------------------------------------------"
