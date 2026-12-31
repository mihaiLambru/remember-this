package app.rememberthis.android

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch

class ShareActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) { super.onCreate(savedInstanceState); enableEdgeToEdge()
        val content = SharedContent.from(intent) ?: run { finish(); return }
        setContent { RememberThisTheme { ShareScreen(content, onFinish = ::finish) } }
    }
}

private sealed interface SharedContent {
    data class Text(val value: String) : SharedContent
    data class Files(val values: List<Uri>, val mimeType: String) : SharedContent
    companion object {
        fun from(intent: Intent): SharedContent? = when (intent.action) {
            Intent.ACTION_SEND -> (intent.getStringExtra(Intent.EXTRA_TEXT)?.let(::Text)
                ?: (intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)?.let { Files(listOf(it), intent.type ?: "application/octet-stream") }))
            Intent.ACTION_SEND_MULTIPLE -> intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.let { Files(it, intent.type ?: "application/octet-stream") }
            else -> null
        }
    }
}

@Composable private fun ShareScreen(content: SharedContent, onFinish: () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val store = remember { PairingStore(context) }
    val discovery = remember { LocalDiscovery(context) { store.all() } }
    val targets by discovery.reachable.collectAsState()
    val status by discovery.status.collectAsState()
    val scope = rememberCoroutineScope(); var sending by remember { mutableStateOf(false) }; var message by remember { mutableStateOf<String?>(null) }
    DisposableEffect(Unit) { discovery.start(); onDispose { discovery.stop() } }
    val kind = if (content is SharedContent.Text) "Text" else "${(content as SharedContent.Files).values.size} file(s)"
    ShareContent(kind, status, targets, sending) { target ->
        scope.launch {
            sending = true
            message = runCatching {
                when (content) {
                    is SharedContent.Text -> TransferClient().sendText(target, content.value, AndroidIdentity(context))
                    is SharedContent.Files -> error("Image and file streaming will be available after the receiver protocol upgrade.")
                }
                "Sent to ${target.mac.name}"
            }.getOrElse { it.message ?: "Transfer failed." }
            sending = false
        }
    }
    if (sending) NotebookDialog("Sending securely…")
    message?.let { NotebookDialog(it, button = "Done", onDismiss = onFinish) }
}

@Composable internal fun ShareContent(kind: String, status: String, targets: List<ReachableMac>, sending: Boolean, onSend: (ReachableMac) -> Unit) {
    val palette = LocalNotebook.current
    Scaffold(
        modifier = Modifier.notebookPage(palette),
        containerColor = Color.Transparent,
        contentColor = palette.ink,
        topBar = { NotebookTopBar("Send with Remember This") }
    ) { padding ->
        LazyColumn(Modifier.padding(padding).fillMaxSize(), contentPadding = PagePadding, verticalArrangement = Arrangement.spacedBy(14.dp)) {
            item {
                Column {
                    Text(kind, style = MaterialTheme.typography.headlineSmall)
                    Text(status, style = MaterialTheme.typography.bodySmall, color = palette.softInk)
                }
            }
            if (targets.isEmpty()) item { NotebookEmptyState("No paired Macs are reachable. Both devices must be on the same local network and Remember This must be running on the Mac.") }
            items(targets, key = { it.mac.id }) { target ->
                SketchButton("Send to ${target.mac.name}", Modifier.fillMaxWidth(), enabled = !sending) { onSend(target) }
            }
        }
    }
}
