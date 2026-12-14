package com.aryankhade.billbox

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // A saved state means Android is re-creating BillBox after killing it
        // in the background, and hands back the intent it was launched with.
        // If that was a share, it was handled before the kill: replace it
        // with a plain launch so the Save to month sheet doesn't open for it
        // a second time. Done before super.onCreate(), where the share plugin
        // reads the intent.
        val action = intent.action
        if (savedInstanceState != null &&
            (action == Intent.ACTION_SEND || action == Intent.ACTION_SEND_MULTIPLE)
        ) {
            intent = Intent(Intent.ACTION_MAIN)
        }
        super.onCreate(savedInstanceState)
    }
}
