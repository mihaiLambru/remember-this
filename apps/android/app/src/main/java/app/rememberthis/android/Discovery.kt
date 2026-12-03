package app.rememberthis.android

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import java.security.MessageDigest

data class ReachableMac(val mac: PairedMac, val host: String, val port: Int)

class LocalDiscovery(context: Context, private val pairings: () -> List<PairedMac>) {
    private val manager = context.getSystemService(NsdManager::class.java)
    private var listener: NsdManager.DiscoveryListener? = null
    private val _reachable = MutableStateFlow<List<ReachableMac>>(emptyList())
    val reachable: StateFlow<List<ReachableMac>> = _reachable
    val status = MutableStateFlow("Searching for paired Macs…")
    private var invitation: PairingInvitation? = null

    fun setPairingInvitation(value: PairingInvitation?) { invitation = value; _reachable.value = emptyList() }

    fun start() {
        stop()
        listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(type: String) = Unit
            override fun onDiscoveryStopped(type: String) = Unit
            override fun onStartDiscoveryFailed(type: String, code: Int) { status.value = "Local discovery is unavailable."; stop() }
            override fun onStopDiscoveryFailed(type: String, code: Int) = Unit
            override fun onServiceLost(service: NsdServiceInfo) { _reachable.value = _reachable.value.filterNot { it.host == service.host?.hostAddress && it.port == service.port } }
            override fun onServiceFound(service: NsdServiceInfo) { manager.resolveService(service, resolver) }
        }
        manager.discoverServices("_rememberthis._tcp.", NsdManager.PROTOCOL_DNS_SD, listener!!)
    }
    private val resolver = object : NsdManager.ResolveListener {
        override fun onResolveFailed(info: NsdServiceInfo, code: Int) = Unit
        override fun onServiceResolved(info: NsdServiceInfo) {
            val attributes = info.attributes.mapValues { String(it.value, Charsets.UTF_8) }
            if (attributes["v"] != "2") return
            val id = attributes["id"]?.lowercase() ?: return
            val pin = attributes["fp"] ?: return
            // v2 publishes the same certificate pin carried by the QR code.
            fun matches(candidate: ByteArray) = encodeBase64Url(candidate) == pin
            val mac = pairings().firstOrNull { it.id == id && matches(it.tlsSpkiSha256) }
                ?: invitation?.takeIf { it.receiverId == id && matches(it.receiverTlsSpkiSha256) }?.let {
                    PairedMac(it.receiverId, "", "Mac ready to pair", it.receiverSigningPublicKey, it.receiverTlsSpkiSha256, ByteArray(0))
                } ?: return
            val host = info.host?.hostAddress ?: return
            val candidate = ReachableMac(mac, host, info.port)
            _reachable.value = (_reachable.value.filterNot { it.mac.id == mac.id } + candidate)
            status.value = "Paired Mac available"
        }
    }
    fun stop() { listener?.let { runCatching { manager.stopServiceDiscovery(it) } }; listener = null; _reachable.value = emptyList() }
}
