package app.rememberthis.android

import app.rememberthis.protocol.v1.*
import com.google.protobuf.ByteString
import okhttp3.*
import java.security.*
import java.security.cert.X509Certificate
import java.security.spec.X509EncodedKeySpec
import javax.net.ssl.*
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.suspendCancellableCoroutine

class TransferClient {
    private fun client(pin: ByteArray): OkHttpClient {
        val trust = object : X509TrustManager {
            override fun getAcceptedIssuers() = emptyArray<X509Certificate>()
            override fun checkClientTrusted(chain: Array<X509Certificate>, authType: String) = Unit
            override fun checkServerTrusted(chain: Array<X509Certificate>, authType: String) { require(chain.size == 1 && sha256(chain[0].publicKey.encoded).contentEquals(pin)) { "The Mac’s secure identity could not be verified." } }
        }
        return OkHttpClient.Builder().sslSocketFactory(SSLContext.getInstance("TLS").also { it.init(null, arrayOf<TrustManager>(trust), SecureRandom()) }.socketFactory, trust).hostnameVerifier { _, _ -> true }.build()
    }

    suspend fun pair(invitation: PairingInvitation, target: ReachableMac, identity: AndroidIdentity, deviceName: String): PairedMac {
        val unsigned = PairingRequest.newBuilder().setRequestId(ByteString.copyFrom(random32())).setReceiverId(invitation.receiverId).setPairingSecret(ByteString.copyFrom(invitation.pairingSecret)).setSenderId(identity.deviceId).setSenderSigningPublicKey(ByteString.copyFrom(identity.rawPublicKey())).setDeviceName(deviceName).setNonce(ByteString.copyFrom(random32())).build()
        val request = unsigned.toBuilder().setSignature(ByteString.copyFrom(identity.sign(unsigned.toByteArray()))).build()
        val reply = once(target, target.mac, "/v2/pair", Envelope.newBuilder().setPairingRequest(request).build())
        require(reply.hasPairingResult()) { "The Mac rejected the pairing request." }
        val result = reply.pairingResult
        require(result.requestId == request.requestId && result.receiverId == invitation.receiverId) { "Invalid pairing response." }
        verify(invitation.receiverSigningPublicKey, result.toBuilder().clearSignature().build().toByteArray(), result.signature.toByteArray())
        require(result.receiverTlsSpkiSha256.toByteArray().contentEquals(invitation.receiverTlsSpkiSha256)) { "The Mac’s secure identity could not be verified." }
        return PairedMac(invitation.receiverId, result.pairingId, result.deviceName, invitation.receiverSigningPublicKey, result.receiverTlsSpkiSha256.toByteArray(), ByteArray(0))
    }

    suspend fun sendText(target: ReachableMac, text: String, identity: AndroidIdentity) = session(target, identity, text.toByteArray(Charsets.UTF_8))

    private suspend fun session(target: ReachableMac, identity: AndroidIdentity, text: ByteArray): Unit = suspendCancellableCoroutine { cont ->
        require(text.size <= 1_048_576) { "Text is limited to 1 MiB." }; val nonce = random32(); var session = ByteArray(0)
        lateinit var socket: WebSocket
        fun fail(t: Throwable) { if (cont.isActive) cont.resumeWithException(t) }
        socket = client(target.mac.tlsSpkiSha256).newWebSocket(request(target, "/v2/transfer"), object : WebSocketListener() {
            override fun onOpen(ws: WebSocket, r: Response) { ws.send(okio.ByteString.of(*Envelope.newBuilder().setSessionHello(SessionHello.newBuilder().setPairingId(target.mac.pairingId).setClientNonce(ByteString.copyFrom(nonce))).build().toByteArray())) }
            override fun onMessage(ws: WebSocket, bytes: okio.ByteString) { try {
                val e = Envelope.parseFrom(bytes.toByteArray())
                when {
                    e.hasSessionChallenge() -> { val c = e.sessionChallenge; require(c.pairingId == target.mac.pairingId && c.clientNonce.toByteArray().contentEquals(nonce) && c.sessionId.size() == 32) { "Invalid session challenge." }; session = c.sessionId.toByteArray(); val a = SessionAuthenticate.newBuilder().setSessionId(c.sessionId).setSignature(ByteString.copyFrom(identity.sign(c.toByteArray()))).build(); ws.send(okio.ByteString.of(*Envelope.newBuilder().setSessionAuthenticate(a).build().toByteArray())) }
                    e.hasSessionAccepted() -> { val a = e.sessionAccepted; require(a.sessionId.toByteArray().contentEquals(session)) { "Invalid session acceptance." }; verify(target.mac.signingPublicKey, a.toBuilder().clearSignature().build().toByteArray(), a.signature.toByteArray()); val u = TransferPayload.newBuilder().setTransferId(java.util.UUID.randomUUID().toString()).setUtf8Text(ByteString.copyFrom(text)).setSessionId(ByteString.copyFrom(session)).build(); ws.send(okio.ByteString.of(*Envelope.newBuilder().setTransferPayload(u.toBuilder().setSignature(ByteString.copyFrom(identity.sign(u.toByteArray())))).build().toByteArray())) }
                    e.hasTransferReceipt() -> { require(e.transferReceipt.accepted) { e.transferReceipt.rejectionReason }; if (cont.isActive) cont.resume(Unit); ws.close(1000, null) }
                    else -> error("Unexpected secure response.")
                }
            } catch (t: Throwable) { fail(t) } }
            override fun onFailure(ws: WebSocket, t: Throwable, r: Response?) { fail(IllegalStateException("Secure connection failed: ${t.message ?: t.javaClass.simpleName}", t)) }
        }); cont.invokeOnCancellation { socket.cancel() }
    }

    private suspend fun once(target: ReachableMac, mac: PairedMac, path: String, e: Envelope): Envelope = suspendCancellableCoroutine { cont ->
        lateinit var socket: WebSocket; socket = client(mac.tlsSpkiSha256).newWebSocket(request(target, path), object : WebSocketListener() { override fun onOpen(ws: WebSocket, r: Response) { ws.send(okio.ByteString.of(*e.toByteArray())) }; override fun onMessage(ws: WebSocket, b: okio.ByteString) { if (cont.isActive) cont.resume(Envelope.parseFrom(b.toByteArray())); ws.close(1000, null) }; override fun onFailure(ws: WebSocket, t: Throwable, r: Response?) { if (cont.isActive) cont.resumeWithException(t) } }); cont.invokeOnCancellation { socket.cancel() }
    }
    private fun request(t: ReachableMac, path: String) = Request.Builder().url("wss://${t.host}:${t.port}$path").header("Sec-WebSocket-Protocol", "rememberthis.v2").header("X-Remember-This-Path", path).build()
}
private fun random32() = ByteArray(32).also { SecureRandom().nextBytes(it) }
private fun sha256(v: ByteArray) = MessageDigest.getInstance("SHA-256").digest(v)
private fun verify(raw: ByteArray, message: ByteArray, signature: ByteArray) { val prefix = byteArrayOf(0x30,0x2a,0x30,0x05,0x06,0x03,0x2b,0x65,0x70,0x03,0x21,0x00); val s = Signature.getInstance("Ed25519"); s.initVerify(KeyFactory.getInstance("Ed25519").generatePublic(X509EncodedKeySpec(prefix + raw))); s.update(message); require(s.verify(signature)) { "Invalid signature." } }
