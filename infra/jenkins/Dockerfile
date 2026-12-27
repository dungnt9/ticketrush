# Jenkins controller with the Docker CLI + compose plugin. The daemon is a separate
# docker:dind container (see docker-compose.yml), as in the official Jenkins Docker guide.
FROM jenkins/jenkins:2.580.3-lts-jdk21

USER root
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl gnupg openssl \
 && install -m 0755 -d /etc/apt/keyrings \
 && curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc \
 && echo "deb [signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
      > /etc/apt/sources.list.d/docker.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends docker-ce-cli docker-compose-plugin \
 && rm -rf /var/lib/apt/lists/*
USER jenkins

# Skip the setup wizard: everything is configured as code (casc.yaml).
ENV JAVA_OPTS="-Djenkins.install.runSetupWizard=false"
# Outside JENKINS_HOME: the volume would otherwise keep an old copy after a rebuild.
ENV CASC_JENKINS_CONFIG=/usr/share/jenkins/casc.yaml
COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt
COPY casc.yaml /usr/share/jenkins/casc.yaml
