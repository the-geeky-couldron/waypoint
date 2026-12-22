package com.waypoint.app

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.OpenInNew
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.DirectionsCar
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.LocationOn
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp

private const val CAR_SIDELOAD_GUIDE_URL =
    "https://github.com/the-geeky-couldron/waypoint/blob/main/docs/guide.md#android-auto"

/** Phone setup explains actual connection/permission state without promising launcher eligibility. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun AndroidAutoSettingsPanel(connected: Boolean, preciseLocation: Boolean, navigating: Boolean,
    directionsSize: CarDirectionsSize, onDirectionsSize: (CarDirectionsSize) -> Unit,
    onLocation: () -> Unit, onUnavailable: () -> Unit) {
    val context = LocalContext.current
    Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(Icons.Default.DirectionsCar, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(28.dp))
            Text(stringResource(R.string.car_settings_title), style = MaterialTheme.typography.titleLarge)
        }
        CarSetupStatus(if(connected)Icons.Default.CheckCircle else Icons.Default.Info,
            stringResource(if(connected)R.string.car_connected else R.string.car_ready_to_connect),
            stringResource(if(connected)R.string.car_sync_explanation else R.string.car_connect_explanation))
        CarSetupStatus(Icons.Default.LocationOn,
            stringResource(if(preciseLocation)R.string.car_location_ready else R.string.car_location_needed),
            stringResource(if(preciseLocation)R.string.car_location_ready_detail else R.string.car_location_needed_detail))
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(stringResource(R.string.car_directions_size), style = MaterialTheme.typography.titleSmall)
            Text(stringResource(R.string.car_directions_size_summary),
                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                CarDirectionsSize.entries.forEach { size ->
                    FilterChip(selected = directionsSize == size, onClick = { onDirectionsSize(size) },
                        label = { Text(stringResource(size.label)) }, modifier = Modifier.heightIn(min = 48.dp))
                }
            }
        }
        if(!connected) {
            Text(stringResource(R.string.car_distribution_explanation),
                style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            CarSideloadGuideDisclosure(navigating = navigating)
        }
        OutlinedButton(onClick = { if(!openAndroidAutoSettings(context))onUnavailable() },
            enabled = !navigating, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
            Text(stringResource(R.string.car_open_settings))
        }
        if(!preciseLocation) TextButton(onClick = onLocation, enabled = !navigating,
            modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
            Text(stringResource(R.string.car_location_settings))
        }
    }
}

@Composable private fun CarSideloadGuideDisclosure(navigating: Boolean) {
    var expanded by remember { mutableStateOf(false) }
    val uriHandler = LocalUriHandler.current
    val chevronRotation by animateFloatAsState(
        targetValue = if (expanded) 180f else 0f,
        animationSpec = tween(durationMillis = 200),
        label = "car_sideload_chevron",
    )
    val stateLabel = stringResource(
        if (expanded) R.string.car_sideload_guide_expanded else R.string.car_sideload_guide_collapsed,
    )
    Surface(
        color = MaterialTheme.colorScheme.surfaceVariant,
        shape = RoundedCornerShape(16.dp),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(Modifier.fillMaxWidth()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .clip(RoundedCornerShape(16.dp))
                    .clickable(role = Role.Button) { expanded = !expanded }
                    .semantics { stateDescription = stateLabel }
                    .padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(
                    stringResource(R.string.car_sideload_guide_title),
                    modifier = Modifier.weight(1f),
                    style = MaterialTheme.typography.titleSmall,
                    color = MaterialTheme.colorScheme.onSurface,
                )
                Icon(
                    Icons.Default.ExpandMore,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.graphicsLayer { rotationZ = chevronRotation },
                )
            }
            AnimatedVisibility(visible = expanded) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(start = 16.dp, end = 16.dp, bottom = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    Text(
                        stringResource(R.string.car_sideload_guide_intro),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    CarSideloadStep("1", stringResource(R.string.car_sideload_step_1))
                    CarSideloadStep("2", stringResource(R.string.car_sideload_step_2))
                    CarSideloadStep("3", stringResource(R.string.car_sideload_step_3))
                    CarSideloadStep("4", stringResource(R.string.car_sideload_step_4))
                    Text(
                        stringResource(R.string.car_sideload_guide_note),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    TextButton(
                        onClick = {
                            try { uriHandler.openUri(CAR_SIDELOAD_GUIDE_URL) } catch (_: Exception) {}
                        },
                        enabled = !navigating,
                        modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                    ) {
                        Text(stringResource(R.string.car_sideload_guide_link))
                        Spacer(Modifier.width(8.dp))
                        Icon(Icons.AutoMirrored.Filled.OpenInNew, null, modifier = Modifier.size(18.dp))
                    }
                }
            }
        }
    }
}

@Composable private fun CarSideloadStep(number: String, text: String) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Text(
            number,
            style = MaterialTheme.typography.bodySmall,
            fontWeight = FontWeight.SemiBold,
            color = MaterialTheme.colorScheme.primary,
            modifier = Modifier.width(16.dp),
        )
        Text(
            text,
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurface,
            modifier = Modifier.weight(1f),
        )
    }
}

@Composable private fun CarSetupStatus(icon: ImageVector, title: String, detail: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top) {
        Icon(icon, null, modifier = Modifier.padding(top = 2.dp).size(20.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(title, style = MaterialTheme.typography.titleMedium)
            Text(detail, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

internal fun openAndroidAutoSettings(context: Context): Boolean {
    val host = "com.google.android.projection.gearhead"
    val settings = Intent("com.google.android.projection.gearhead.SETTINGS").setPackage(host)
    val intent = if(settings.resolveActivity(context.packageManager) != null) settings else {
        // Some hosts don't expose their settings action. Android's app-info page is a safe fallback.
        try { context.packageManager.getApplicationInfo(host,0) }
        catch(_: android.content.pm.PackageManager.NameNotFoundException) { return false }
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:$host"))
    }
    return try { context.startActivity(intent);true }
    catch(_: ActivityNotFoundException) { false }
    catch(_: SecurityException) { false }
}

internal val CarDirectionsSize.label: Int get() = when(this) {
    CarDirectionsSize.STANDARD -> R.string.settings_size_standard
    CarDirectionsSize.LARGE -> R.string.settings_size_large
    CarDirectionsSize.EXTRA_LARGE -> R.string.car_directions_size_extra_large
}
