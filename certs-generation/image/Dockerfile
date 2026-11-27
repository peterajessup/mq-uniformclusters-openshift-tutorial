FROM registry.access.redhat.com/ubi9/ubi-minimal:latest

USER root
RUN microdnf install -y --nodocs java-1.8.0-openjdk-headless openssl make \
  && microdnf clean all

RUN mkdir /certs

COPY src /src

ENTRYPOINT []
