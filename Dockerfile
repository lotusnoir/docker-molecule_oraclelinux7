FROM oraclelinux:7.9
LABEL maintainer="lotusnoir"

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ENV container=docker
ENV LANG=en_US.UTF-8
ENV LC_ALL=en_US.UTF-8
STOPSIGNAL SIGRTMIN+3

# Ansible itself runs on the controller: only Python is needed here.
# "ulimit": this old rpm tries every file descriptor Docker allows, which takes minutes.
# The repository metadata stay in the image: yum only downloads again what has changed since the build
RUN ulimit -n 1024 \
    && yum -y install oracle-epel-release-el7 \
    && yum -y update \
    && yum -y install \
        cronie curl dbus hostname initscripts iproute kmod logrotate \
        procps-ng python-cryptography python3 python3-pip sudo tar vim wget which \
    && yum clean all \
    && yum makecache fast \
    && rm -rf /tmp/* /var/tmp/* /usr/share/doc/* /usr/share/man/*

# These services cannot create their own namespaces in a container
RUN sed -i 's/PrivateNetwork=yes/PrivateNetwork=no/; s/PrivateDevices=yes/PrivateDevices=no/' \
        /lib/systemd/system/systemd-{localed,hostnamed,timedated}.service

# Test only, NEVER reuse this image elsewhere: sudo without authentication for "become".
# The AppArmor profile of unix_chkpwd on Ubuntu hosts prevents the default PAM stack from reading /etc/shadow
RUN printf 'auth sufficient pam_permit.so\naccount sufficient pam_permit.so\nsession sufficient pam_permit.so\n' > /etc/pam.d/sudo

# The old network service starts by default and cannot work in a container
RUN chkconfig network off

# Last step on systemd: a package upgrade puts these links back.
# Nothing here belongs to a container (udev, getty, sysctl, kernel modules, mounts), and each extra
# service uses inotify instances, limited to 128 for all the containers of a host by default
RUN find /lib/systemd/system/sysinit.target.wants -mindepth 1 ! -name systemd-tmpfiles-setup.service -delete \
    && rm -f /etc/systemd/system/*.wants/* \
        /lib/systemd/system/multi-user.target.wants/* \
        /lib/systemd/system/local-fs.target.wants/* \
        /lib/systemd/system/basic.target.wants/* \
        /lib/systemd/system/sockets.target.wants/*udev* \
        /lib/systemd/system/sockets.target.wants/*initctl*

# No VOLUME: Molecule never removes them, each run would leave orphans. systemd mounts /run itself (--privileged)
COPY container-init /usr/local/sbin/container-init
ENTRYPOINT ["/usr/local/sbin/container-init"]
