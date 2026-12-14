FROM ubuntu:18.04

#libavcodec58 \
#libavformat58 \
RUN \
    export DEBIAN_FRONTEND=noninteractive && \
    apt-get -y update && \
    apt-get -y install \
        ca-certificates \
        openbox \
        tightvncserver \
        unzip \
        wget \
        xterm \
        \
        python3 \
        libappindicator3-1 \
        libgbm1 \
        libxss1 \
        libxslt1.1 \
        xdg-utils \
        libasound2 \
        fonts-liberation \
        fonts-dejavu-core \
        fonts-dejavu-extra \
        libavcodec57 \
        libavformat57 \
        libnspr4 \
        libnss3 \
        zstd \
        \
        libcurl3-gnutls \
        libcurl3-nss \
        libcurl4 \
        libu2f-udev \
        libvulkan1 \
        && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists /usr/share/{doc,man} && \
    useradd -m -s /bin/bash tws


# Pinned: a version or checksum that is no longer served fails the build
# instead of silently installing something else.
ARG CHROME_VERSION=159.0.8154.58-1
ARG CHROME_SHA256=5ab9d93f3a84a2b1d9b5f40ef0561a5f67a242c073988054654f97ba2fa98e9a
RUN \
    wget -O /tmp/chrome.deb https://dl.google.com/linux/chrome/deb/pool/main/g/google-chrome-stable/google-chrome-stable_${CHROME_VERSION}_amd64.deb && \
    echo "${CHROME_SHA256}  /tmp/chrome.deb" | sha256sum -c - && \
    dpkg -i /tmp/chrome.deb && \
    rm /tmp/chrome.deb && \
    sed -ie 's/^exec.*/\0 --no-sandbox/' /opt/google/chrome/google-chrome

# IBKR only serves the current installer, so each version is mirrored as a
# release asset of this repository (release tag: tws-<version>).
ARG TWS_VERSION=10.50.1k
ARG TWS_SHA256=988851b9e6b95692c772940088ba62ab8e0fd204f637566a09d1607e5aeab7d8
RUN \
    wget -O /tmp/tws.sh https://github.com/lived-tw/docker-tws/releases/download/tws-${TWS_VERSION}/tws-stable-standalone-linux-x64.sh && \
    echo "${TWS_SHA256}  /tmp/tws.sh" | sha256sum -c - && \
        runuser -u tws -- mkdir -p /home/tws/.vnc && \
        echo x | vncpasswd -f > /home/tws/.vnc/passwd && \
        chown -R tws: /home/tws/.vnc && \
        chmod -R go= /home/tws/.vnc && \
        runuser -u tws -- tightvncserver :0 && \
        runuser -u tws -- env DISPLAY=:0 bash /tmp/tws.sh -q -dir /home/tws/Jts/current && \
        rm -rf /home/tws/.vnc && \
    rm /tmp/tws.sh && \
    \
    mv /home/tws /home/tws.pristine && \
    mkdir -v /home/tws && \
    chown -v tws: /home/tws

USER root
ADD https://github.com/krallin/tini/releases/download/v0.19.0/tini /tini
RUN chmod +x /tini
ENTRYPOINT ["/tini", "--"]

COPY configs/openbox_rc.xml /etc/xdg/openbox/rc.xml

ARG IBC_VERSION=3.24.2
ARG IBC_SHA256=cc097ca1dfa75413a5fbe02e4743050af15f3308eb6a97c769b3cff9850c80c5
RUN \
    wget -O /tmp/ibc.zip https://github.com/IbcAlpha/IBC/releases/download/${IBC_VERSION}/IBCLinux-${IBC_VERSION}.zip && \
    echo "${IBC_SHA256}  /tmp/ibc.zip" | sha256sum -c - && \
        mkdir -p /opt/ibc && \
        unzip -d /opt/ibc /tmp/ibc.zip && \
        chmod +x /opt/ibc/*.sh /opt/ibc/*/*.sh && \
    rm /tmp/ibc.zip

COPY . /opt/docker-tws
EXPOSE 5900 5901 7496 7497 7462 7463
CMD ["/opt/docker-tws/start.py"]
