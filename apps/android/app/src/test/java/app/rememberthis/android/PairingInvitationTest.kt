package app.rememberthis.android

import org.junit.Assert.assertNotNull
import org.junit.Test
import app.rememberthis.protocol.v1.PairingInvitation as WirePairingInvitation
import com.google.protobuf.ByteString

class PairingInvitationTest {
    @Test fun rejectsWrongProtocolVersion() {
        val bytes = WirePairingInvitation.newBuilder().setProtocolMajorVersion(3).build().toByteArray()
        val value = "rememberthis://pair?d=${encodeBase64Url(bytes)}"
        val error = runCatching { PairingInvitation.fromUri(value, 0) }.exceptionOrNull()
        assertNotNull(error)
    }

    @Test fun acceptsGeneratedV2Invitation() {
        val wire = WirePairingInvitation.newBuilder()
            .setProtocolMajorVersion(2)
            .setReceiverId("3b049f47-817d-4a7f-ae2d-6f8755910961")
            .setReceiverSigningPublicKey(ByteString.copyFrom(ByteArray(32)))
            .setReceiverTlsSpkiSha256(ByteString.copyFrom(ByteArray(32)))
            .setPairingSecret(ByteString.copyFrom(ByteArray(32)))
            .setExpiresAtUnixSeconds(10)
            .build()
        val parsed = PairingInvitation.fromUri("rememberthis://pair?d=${encodeBase64Url(wire.toByteArray())}", 0)
        org.junit.Assert.assertEquals(wire.receiverId, parsed.receiverId)
    }
}
