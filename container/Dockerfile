FROM debian:12-slim

ENV EASYRSA_BATCH=1 \
    OVPN_PORT=1194 \
    OVPN_PROTO=tcp \
    OVPN_NETWORK=10.8.0.0/24 \
    OVPN_DNS=1.1.1.1 \
    OVPN_REMOTE=127.0.0.1 \
    OUTPUT_DIR=/output

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        openvpn \
        easy-rsa \
        iptables \
        dnsmasq \
        iproute2 \
        ca-certificates \
        procps \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

COPY openvpn /opt/openvpn
COPY iptables /opt/iptables
COPY dns /opt/dns

RUN ln -sf /opt/dns/dnsmasq.conf /etc/dnsmasq.conf \
    && chmod +x /opt/openvpn/entrypoint.sh /opt/openvpn/gen_certs.sh /opt/iptables/nat.sh

VOLUME ["/output"]
EXPOSE 1194/tcp

ENTRYPOINT ["/opt/openvpn/entrypoint.sh"]
