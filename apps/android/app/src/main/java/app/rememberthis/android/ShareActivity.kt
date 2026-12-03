package app.rememberthis.android

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch

class ShareActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) { super.onCreate(savedInstanceState)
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

@OptIn(ExperimentalMaterial3Api::class)
@Composable private fun ShareScreen(content: SharedContent, onFinish: () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val store = remember { PairingStore(context) }
    val discovery = remember { LocalDiscovery(context) { store.all() } }
    val targets by discovery.reachable.collectAsState()
    val status by discovery.status.collectAsState()
    val scope = rememberCoroutineScope(); var sending by remember { mutableStateOf(false) }; var message by remember { mutableStateOf<String?>(null) }
    DisposableEffect(Unit) { discovery.start(); onDispose { discovery.stop() } }
    Scaffold(topBar = { TopAppBar(title = { Text("Send with Remember This") }) }) { padding ->
        LazyColumn(Modifier.padding(padding).fillMaxSize(), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            item { Text(if (content is SharedContent.Text) "Text" else "${(content as SharedContent.Files).values.size} file(s)", style = MaterialTheme.typography.titleMedium) }
            item { Text(status, style = MaterialTheme.typography.bodySmall) }
            if (targets.isEmpty()) item { Text("No paired Macs are reachable. Both devices must be on the same local network and Remember This must be running on the Mac.") }
            items(targets, key = { it.mac.id }) { target -> Button(enabled = !sending, modifier = Modifier.fillMaxWidth(), onClick = {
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
            }) { Text("Send to ${target.mac.name}") } }
        }
    }
    if (sending) AlertDialog(onDismissRequest = {}, confirmButton = {}, text = { Text("Sending securely…") })
    message?.let { AlertDialog(onDismissRequest = onFinish, confirmButton = { TextButton(onFinish) { Text("Done") } }, text = { Text(it) }) }
}
