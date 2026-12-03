package app.rememberthis.android

import java.util.UUID
import app.rememberthis.protocol.v1.PairingInvitation as WirePairingInvitation

data class PairedMac(
    val id: String,
    val pairingId: String,
    val name: String,
    val signingPublicKey: ByteArray,
    val tlsSpkiSha256: ByteArray,
    val certificateDer: ByteArray
)

data class PairingInvitation(
    val receiverId: String,
    val receiverSigningPublicKey: ByteArray,
    val receiverTlsSpkiSha256: ByteArray,
    val pairingSecret: ByteArray,
    val expiresAtSeconds: Long
) {
    companion object {
        /** Strict reader for the deterministic PairingInvitation protobuf in packages/protocol. */
        fun fromUri(value: String, nowSeconds: Long = System.currentTimeMillis() / 1000): PairingInvitation {
            val uri = java.net.URI(value)
            require(uri.scheme == "rememberthis" && uri.host == "pair") { "Not a Remember This pairing code." }
            val payload = uri.rawQuery?.split("&")?.firstOrNull { it.startsWith("d=") }?.removePrefix("d=")
                ?: error("The pairing code is incomplete.")
            val wire = WirePairingInvitation.parseFrom(decodeBase64Url(payload))
            require(wire.protocolMajorVersion == 2) { "This pairing code uses an unsupported protocol version." }
            val id = wire.receiverId
            require(runCatching { UUID.fromString(id) }.isSuccess) { "The pairing code is invalid." }
            val signing = wire.receiverSigningPublicKey.toByteArray()
            val pin = wire.receiverTlsSpkiSha256.toByteArray()
            val secret = wire.pairingSecret.toByteArray()
            val expiry = wire.expiresAtUnixSeconds
            require(signing.size == 32 && pin.size == 32 && secret.size == 32) { "The pairing code is invalid." }
            require(expiry > nowSeconds) { "This pairing code has expired. Generate a new code on the Mac." }
            return PairingInvitation(id.lowercase(), signing, pin, secret, expiry)
        }
    }
}

fun decodeBase64Url(value: String): ByteArray = java.util.Base64.getUrlDecoder().decode(value)
fun encodeBase64Url(value: ByteArray): String = java.util.Base64.getUrlEncoder().withoutPadding().encodeToString(value)
