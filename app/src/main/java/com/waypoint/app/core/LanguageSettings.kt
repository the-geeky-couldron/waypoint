package com.waypoint.app

import androidx.appcompat.app.AppCompatDelegate
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.Language
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import androidx.core.os.LocaleListCompat

@Composable
internal fun LanguageSettings() {
    var expanded by remember { mutableStateOf(false) }
    val languages = listOf(
        "en" to stringResource(R.string.language_english),
        "fr" to stringResource(R.string.language_french),
        "it" to stringResource(R.string.language_italian),
        "es" to stringResource(R.string.language_spanish),
        "de" to stringResource(R.string.language_german),
        "pt" to stringResource(R.string.language_portuguese),
        "hi" to stringResource(R.string.language_hindi),
        "pl" to stringResource(R.string.language_polish),
        "zh-CN" to stringResource(R.string.language_chinese),
    )
    // Each translation names itself, so an unsupported device language shows the text actually in use.
    val selected = stringResource(R.string.language_tag)

    Column(verticalArrangement=Arrangement.spacedBy(8.dp)) {
        Text(stringResource(R.string.language_title),style=MaterialTheme.typography.titleMedium)
        Box {
            Surface(
                modifier=Modifier.fillMaxWidth().heightIn(min=56.dp).clickable(role=Role.Button) { expanded=true },
                shape=RoundedCornerShape(12.dp),
                color=MaterialTheme.colorScheme.surfaceVariant,
            ) {
                Row(Modifier.padding(horizontal=16.dp,vertical=12.dp),verticalAlignment=Alignment.CenterVertically) {
                    Icon(Icons.Default.Language,null,tint=MaterialTheme.colorScheme.primary)
                    Spacer(Modifier.width(12.dp))
                    Text(languages.first { it.first==selected }.second,Modifier.weight(1f),style=MaterialTheme.typography.bodyLarge)
                    Icon(Icons.Default.ExpandMore,null,tint=Muted)
                }
            }
            DropdownMenu(expanded=expanded,onDismissRequest={expanded=false},containerColor=MaterialTheme.colorScheme.surfaceVariant) {
                languages.forEach { (tag,label) ->
                    DropdownMenuItem(
                        text={Text(label)},
                        onClick={
                            expanded=false
                            if(AppCompatDelegate.getApplicationLocales()[0]?.toLanguageTag()!=tag)
                                AppCompatDelegate.setApplicationLocales(LocaleListCompat.forLanguageTags(tag))
                        },
                        trailingIcon={if(tag==selected)Icon(Icons.Default.Check,null,tint=MaterialTheme.colorScheme.primary)},
                    )
                }
            }
        }
    }
}
