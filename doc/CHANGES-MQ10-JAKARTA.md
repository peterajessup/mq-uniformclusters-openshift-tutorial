# Changes: Jakarta JMS and MQ 10 migration

This document records the changes made to move the tutorial from
`javax.jms` and an MQ 9.x server to **Jakarta Messaging 3.0** and
**IBM MQ 10.0**, and to make the certificate generation step work with
Podman on macOS.

## Summary

| Area | Before | After |
|---|---|---|
| JMS API | `javax.jms:javax.jms-api:2.0.1` | `jakarta.jms:jakarta.jms-api:3.0.0` |
| MQ client library | `com.ibm.mq:com.ibm.mq.allclient:9.3.0.0` | `com.ibm.mq:com.ibm.mq.jakarta.client:10.0.0.0` |
| Queue manager version | `9.2.5.0-r3` (in git) | `10.0.0.0-r4` |
| Queue manager license | `L-RJON-C7QG3S` (in git) | `L-UMVX-XYNRAD` (`use: NonProduction`) |
| Cert generator base image | `icr.io/ibm-messaging/mq:latest` | `registry.access.redhat.com/ubi9/ubi-minimal:latest` |

## 1. Java client: `javax.jms` to `jakarta.jms`

Files: [`mq-jms-ccdt/pom.xml`](../mq-jms-ccdt/pom.xml),
[`Getter.java`](../mq-jms-ccdt/src/main/java/com/ibm/clientengineering/mq/samples/Getter.java),
[`Putter.java`](../mq-jms-ccdt/src/main/java/com/ibm/clientengineering/mq/samples/Putter.java)

- Maven dependencies changed as shown in the table above.
- Imports changed:

  | Before | After |
  |---|---|
  | `javax.jms.*` | `jakarta.jms.*` |
  | `com.ibm.mq.jms.MQConnectionFactory` | `com.ibm.mq.jakarta.jms.MQConnectionFactory` |
  | `com.ibm.msg.client.wmq.WMQConstants` | `com.ibm.msg.client.jakarta.wmq.WMQConstants` |

- No method calls changed.
- `Config.java` was not changed. Its `javax.net.ssl.*` references are JDK
  TLS system properties, not JMS.
- The MQ client classes are still Java 8 bytecode, so the compiler level and
  the `ibmjava:jre` base image in the root `Dockerfile` are unchanged.
- The client is pinned to **10.0.0.0** to match the queue managers.
  10.0.1.0 is also published, and the package names are the same.
- The build was checked with `mvn package`. The resulting jar contains no
  `javax/jms` references. The apps have not yet been run against the queue
  managers (see "Not verified" below).

## 2. Queue managers: MQ 10

Files: [`mq-resources/qmgr-qm1.yaml`](../mq-resources/qmgr-qm1.yaml),
`qmgr-qm2.yaml`, `qmgr-qm3.yaml`, and
[`mq-resources-2/qmgr-qm4.yaml`](../mq-resources-2/qmgr-qm4.yaml)

- `spec.version` is `10.0.0.0-r4` and `spec.license.license` is
  `L-UMVX-XYNRAD` ("IBM MQ Advanced for Non-Production Environment 10.0").
  `spec.license.use` stays `NonProduction`.
- The installed MQ Operator (4.1.0) supports MQ 9.4.x and 10.0.x only.
  It rejects 9.2 and 9.3 versions.
- The operator rejects the old license ID for MQ 10. The valid IDs for
  `10.0.1.0-r1` were `L-VCNK-GTT2F3`, `L-DPTV-SYNAFJ`, `L-CXDB-XTZ9J8`,
  `L-UMVX-XYNRAD`, `L-GWLM-M6WVZU` (Developer, `use: Development` only) and
  `L-MKDD-7KHY2Q`.
  Use `L-VCNK-GTT2F3` if you license through Cloud Pak for Integration.
- A server-side dry-run accepted `10.0.1.0-r1` with this license, but when
  deploying, the operator reported that the version was not compatible with
  the license. Changing to `10.0.0.0-r4` resolved it. A dry-run is therefore
  not a complete check of version and license compatibility.
- Other resources were not changed: the ConfigMaps, the CCDT files, the
  certificates and the demo scripts.

## 3. Certificate generation

Files: [`certs-generation/generate.sh`](../certs-generation/generate.sh),
[`image/Dockerfile`](../certs-generation/image/Dockerfile),
[`image/src/Makefile`](../certs-generation/image/src/Makefile)

The generator image was only used as a toolbox for `openssl`, `keytool` and
`make`. Nothing from the MQ image is used.

- **Base image:** changed to `ubi9/ubi-minimal`. The MQ image no longer ships
  `microdnf`, which the Dockerfile relied on. The new image has it, needs no
  registry login, and is about 327 MB instead of about 894 MB.
- **Makefile:** removed a duplicate `-sha256` flag from the `openssl req` and
  `openssl x509` rules. OpenSSL 3 (in UBI 9) rejects a repeated digest option.
  The digest is unchanged, because the flag remains once on each command.
- **Platform:** removed `--platform linux/amd64`. Under amd64 emulation on
  Apple Silicon, `keytool` hung intermittently. The image is multi-arch, so
  Podman now uses the host architecture.
- **Output:** the script no longer bind-mounts `certs-generation/certs` into
  the container. On macOS, the Podman VM can be denied access to folders such
  as `~/Documents`, which fails with
  `Error: statfs ...: operation not permitted`. The script now runs the
  generator in a named container and copies the files out with `podman cp`.
  `/certs` is created in the image, because it used to come from the mount.
  The container is removed afterwards, including when generation fails.
- Generated files are the same as before: the CA, the MQ server key and
  certificate, and the putter and getter keystores. They are written to
  `certs-generation/certs/`, where `01-setup.sh` and `02-build-apps.sh`
  read them.
- Tested by running `generate.sh` from `~/Documents` on Apple Silicon. All
  certificates verified against the CA, and the keystores held the expected
  entries.

## Other changes in the working tree

These were made before this migration work and are not covered above:

- `docker` was replaced with `podman` in `02-build-apps.sh` and
  `certs-generation/generate.sh`.
- The `demo-scripts/deploy-test-apps-*.sh` scripts were replaced by
  `demo-scripts/deploy-test-apps.sh`.
- Many files show mode-only changes in git, with no content changes.

## Verified by running

- `01-setup.sh` and `02-build-apps.sh` ran correctly end to end, including
  certificate generation, creating the queue managers and building the apps
  image.
- The queue managers deploy, and the entitlement key can pull the MQ 10
  images from `cp.icr.io`.

## Not verified

- The demo itself (`03-setup-additional-qmgr.sh` and the `demo-scripts/`),
  including the Jakarta `Putter` and `Getter` apps connecting to the MQ
  10.0.0.0 queue managers and the uniform cluster rebalancing connections.
