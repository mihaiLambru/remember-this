/// Which peers the receiver talks to: this machine, the local network, or a
/// private VPN. This only narrows exposure; pairing and signatures authorize.
public enum PeerAddress {
    public static func isAllowed(_ host: String) -> Bool {
        let value = host.lowercased()
        if value == "localhost" || value == "::1" { return true }
        if value.hasPrefix("10.") || value.hasPrefix("192.168.") || value.hasPrefix("fc") || value.hasPrefix("fd") || value.hasPrefix("fe80:") { return true }
        let parts = value.split(separator: ".")
        guard parts.count > 1, let second = Int(parts[1]) else { return false }
        if parts[0] == "172" { return (16...31).contains(second) }
        // 100.64.0.0/10, the shared range Tailscale assigns addresses from.
        if parts[0] == "100" { return (64...127).contains(second) }
        return false
    }
}
