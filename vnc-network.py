"""Met à jour les sources IPv4 autorisées à joindre TigerVNC dans le LXC."""

import json
import subprocess
import sys
from ipaddress import IPv4Network, collapse_addresses
from pathlib import Path


PRIVATE_RANGES = tuple(map(IPv4Network, ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "100.64.0.0/10")))


def permitted(network):
    return any(network.subnet_of(private) for private in PRIVATE_RANGES)


def client_networks():
    interfaces = json.loads(subprocess.check_output(["ip", "-j", "-4", "address", "show"]))
    networks = []
    for interface in interfaces:
        if interface["ifname"] == "eth0":
            for address in interface["addr_info"]:
                network = IPv4Network((address["local"], address["prefixlen"]), strict=False)
                if address["scope"] == "global" and permitted(network):
                    networks.append(network)

    vpn = Path("/etc/codex-vnc-vpn")
    if vpn.exists():
        try:
            network = IPv4Network(vpn.read_text().strip())
            if not permitted(network):
                raise ValueError("un sous-réseau privé est requis")
            networks.append(network)
        except ValueError as error:
            print(f"Réseau VPN ignoré dans {vpn} ({error}).", file=sys.stderr)
    return list(collapse_addresses(networks))


def main():
    networks = ", ".join(map(str, client_networks()))
    rules = f'iifname "eth0" ip saddr {{ {networks} }} tcp dport 5901 accept\n' if networks else ""
    directory = Path("/run/codex-vnc-network")
    directory.mkdir(mode=0o700, exist_ok=True)
    active = directory / "clients.nft"
    if active.exists() and active.read_text() == rules:
        return
    pending = directory / "clients.tmp"
    pending.write_text(rules)
    pending.replace(active)
    try:
        subprocess.run(["systemctl", "reload", "nftables.service"], check=True)
    except subprocess.CalledProcessError:
        active.unlink()
        raise


if __name__ == "__main__":
    main()
