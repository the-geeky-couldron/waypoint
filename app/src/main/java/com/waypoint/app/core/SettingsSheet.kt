package com.waypoint.app

import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.Role
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.annotation.StringRes
import android.content.Intent
import android.provider.Settings
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.automirrored.filled.VolumeUp
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt

/** The main settings page. Its sheet, sub-pages and dialogs belong to [WaypointApp]. */
@OptIn(ExperimentalMaterial3Api::class,ExperimentalLayoutApi::class)
@Composable internal fun SettingsContent(
    state:NavState,controller:NavigationController,updater:AppUpdater,offlineAreas:Int,
    googleWebLookupsEnabled:Boolean,mapPlacePinsEnabled:Boolean,
    onToggleHolidayTheme:(Boolean)->Unit,onGoogleWebLookups:(Boolean)->Unit,onMapPlacePins:(Boolean)->Unit,
    onOfflineMaps:()->Unit,onFeedback:()->Unit,onClearPlaces:()->Unit,onMessage:(String)->Unit,
    scroll:ScrollState=rememberScrollState(),
) {
    val context=LocalContext.current
    val holiday=LocalHolidayTheme.current
    val holidayPalette=holiday.palette
    val shellPanel=if(holiday.isActive)holidayPalette.surface else Panel
    val shellAccent=holidayPalette.accent
    val carSettingsUnavailable=stringResource(R.string.car_settings_unavailable)
    Column(Modifier.padding(horizontal=24.dp).verticalScroll(scroll),verticalArrangement=Arrangement.spacedBy(16.dp)) {
        Text(stringResource(R.string.settings_title),style=MaterialTheme.typography.headlineLarge)
        HolidayGarlandDivider(holiday.effectivePhase)
        SettingsHeading(R.string.settings_group_general)
        LanguageSettings()
        if (holiday.isWindowOpen) {
            SettingRow(
                stringResource(R.string.settings_holiday_theme),
                stringResource(R.string.settings_holiday_theme_summary),
                holiday.userEnabled,
            ) { onToggleHolidayTheme(!holiday.userEnabled) }
        }
        SettingRow(stringResource(R.string.settings_imperial),stringResource(R.string.settings_imperial_summary),state.imperial,controller::toggleUnits)
        UpdatePanel(updater, state.navigating)
        ListItem(
            headlineContent={Text(stringResource(R.string.settings_offline_maps))},
            supportingContent={Text(stringResource(R.string.settings_offline_maps_summary,offlineAreas))},
            leadingContent={Icon(Icons.Default.Download,null,tint=shellAccent)},
            trailingContent={Icon(Icons.AutoMirrored.Filled.ArrowForward,null,tint=Muted)},
            modifier=Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).clickable(onClick=onOfflineMaps),
            colors=ListItemDefaults.colors(containerColor=shellPanel,headlineColor=holidayPalette.paper,supportingColor=holidayPalette.muted),
        )
        HorizontalDivider(color=MaterialTheme.colorScheme.outlineVariant)
        SettingsHeading(R.string.settings_group_voice)
        SettingRow(stringResource(R.string.settings_voice),stringResource(R.string.settings_voice_summary),state.voice,controller::toggleVoice)
        VoiceVolumeControl(state.voiceVolumePercent,controller::setVoiceVolumePercent)
        SettingRow(stringResource(R.string.settings_world_voice),stringResource(R.string.settings_world_voice_summary),state.gameVoice,controller::toggleGameVoice)
        SettingRow(stringResource(R.string.settings_speed_warning),stringResource(R.string.settings_speed_warning_summary),state.speedWarning,controller::toggleSpeedWarning)
        HorizontalDivider(color=MaterialTheme.colorScheme.outlineVariant)
        SettingsHeading(R.string.nav_map)
        Text(stringResource(R.string.settings_map_theme),style=MaterialTheme.typography.titleSmall)
        Text(stringResource(R.string.settings_map_theme_summary),style=MaterialTheme.typography.bodySmall,color=Muted)
        FlowRow(horizontalArrangement=Arrangement.spacedBy(8.dp),
            verticalArrangement=Arrangement.spacedBy(4.dp)) {
            MapThemeMode.entries.forEach { mode ->
                FilterChip(selected=state.mapTheme==mode,onClick={controller.setMapTheme(mode)},
                    label={Text(stringResource(mode.label))},modifier=Modifier.heightIn(min=48.dp))
            }
        }
        SettingRow(stringResource(R.string.settings_perspective),stringResource(R.string.settings_perspective_summary),state.tilted,controller::toggleTilt)
        SettingRow(stringResource(R.string.settings_north_up),stringResource(R.string.settings_north_up_summary),state.keepMapNorthUp,controller::toggleMapOrientation)
        SettingRow(stringResource(R.string.settings_place_pins),stringResource(R.string.settings_place_pins_summary),mapPlacePinsEnabled,{onMapPlacePins(!mapPlacePinsEnabled)})
        SettingRow(
            stringResource(R.string.settings_adaptive_name_size),
            stringResource(R.string.settings_adaptive_name_size_summary),
            state.adaptiveNameSize,
            { controller.setAdaptiveNameSize(!state.adaptiveNameSize) },
        )
        if(state.adaptiveNameSize) {
            Column(Modifier.fillMaxWidth().padding(horizontal=4.dp)) {
                var previewStrength by remember(state.adaptiveNameStrength) {
                    mutableIntStateOf(state.adaptiveNameStrength)
                }
                val title=stringResource(R.string.settings_adaptive_name_strength)
                val value=stringResource(R.string.settings_adaptive_name_strength_value,previewStrength)
                Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically) {
                    Text(title,Modifier.weight(1f),style=MaterialTheme.typography.titleSmall)
                    Text(value,style=MaterialTheme.typography.titleSmall,color=shellAccent)
                }
                Slider(
                    value=previewStrength.toFloat(),
                    onValueChange={previewStrength=it.roundToInt()},
                    onValueChangeFinished={controller.setAdaptiveNameStrength(previewStrength)},
                    valueRange=0f..100f,
                    steps=9,
                    modifier=Modifier.semantics { contentDescription=title;stateDescription=value },
                    colors=SliderDefaults.colors(thumbColor=shellAccent,
                        activeTrackColor=shellAccent,inactiveTrackColor=Muted.copy(alpha=.35f)),
                )
            }
        }
        CursorModelSettings(state,controller)
        HorizontalDivider(color=MaterialTheme.colorScheme.outlineVariant)
        SettingsHeading(R.string.settings_map_controls)
        Text(stringResource(R.string.settings_map_controls_summary),
            style=MaterialTheme.typography.bodySmall, color=Muted)
        Text(stringResource(R.string.settings_size), style=MaterialTheme.typography.titleSmall)
        FlowRow(horizontalArrangement=Arrangement.spacedBy(8.dp),
            verticalArrangement=Arrangement.spacedBy(4.dp)) {
            HudSize.entries.forEach { size ->
                FilterChip(selected=state.hudSize==size,onClick={controller.setHudSize(size)},
                    label={Text(stringResource(when(size) { HudSize.COMPACT->R.string.settings_size_compact; HudSize.STANDARD->R.string.settings_size_standard; HudSize.LARGE->R.string.settings_size_large }))},modifier=Modifier.heightIn(min=48.dp))
            }
        }
        Text(stringResource(R.string.settings_side), style=MaterialTheme.typography.titleSmall)
        FlowRow(horizontalArrangement=Arrangement.spacedBy(8.dp),
            verticalArrangement=Arrangement.spacedBy(4.dp)) {
            listOf<Pair<HudSide?,String>>(null to stringResource(R.string.settings_side_original), HudSide.LEFT to stringResource(R.string.settings_side_left), HudSide.RIGHT to stringResource(R.string.settings_side_right))
                .forEach { (side,label) ->
                    FilterChip(selected=state.hudSide==side,onClick={controller.setHudSide(side)},
                        label={Text(label)},modifier=Modifier.heightIn(min=48.dp))
                }
        }
        HorizontalDivider(color=MaterialTheme.colorScheme.outlineVariant)
        AndroidAutoSettingsPanel(state.carConnected,controller.hasLocationPermission(),state.navigating,
            state.carDirectionsSize,controller::setCarDirectionsSize,
            onLocation={context.openAppSettings()},
            onUnavailable={onMessage(carSettingsUnavailable)})
        HorizontalDivider(color=MaterialTheme.colorScheme.outlineVariant)
        SettingsHeading(R.string.settings_group_privacy)
        SettingRow(stringResource(R.string.settings_google),stringResource(R.string.settings_google_summary),googleWebLookupsEnabled,{onGoogleWebLookups(!googleWebLookupsEnabled)})
        TextButton(onClick=onClearPlaces) { Text(stringResource(R.string.settings_clear_history),color=MaterialTheme.colorScheme.error) }
        HorizontalDivider(color=MaterialTheme.colorScheme.outlineVariant)
        SettingsHeading(R.string.settings_location_sensors)
        Text(stringResource(state.locationProvider),style=MaterialTheme.typography.bodyMedium)
        Text(stringResource(state.sensorDescription),style=MaterialTheme.typography.bodySmall,color=Muted)
        Text(stringResource(state.headingStatus),style=MaterialTheme.typography.bodySmall,color=if(state.headingReliable)shellAccent else Color(0xFFFFCF89))
        if(state.fix!=null)Text(stringResource(R.string.settings_accuracy,state.accuracy.roundToInt()),style=MaterialTheme.typography.bodySmall,color=Muted)
        state.satellitesVisible?.let{Text(stringResource(R.string.settings_satellites,state.satellitesUsed ?: 0,it),style=MaterialTheme.typography.bodySmall,color=Muted)}
        Text(stringResource(state.gpsStatus),style=MaterialTheme.typography.bodyMedium,color=Muted)
        TextButton(onClick={context.openOrExplain(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))}) { Text(stringResource(R.string.settings_open_location)) }
        TextButton(onClick={context.openAppSettings()}) { Text(stringResource(R.string.settings_location_permissions)) }
        HorizontalDivider(color=MaterialTheme.colorScheme.outlineVariant)
        SettingsHeading(R.string.settings_group_about)
        FeedbackSettingsRow(onClick=onFeedback)
        CommunitySettingsRow()
        KoFiSettingsRow()
        Text("WAYPOINT",style=MaterialTheme.typography.headlineMedium,color=shellAccent)
        Text(stringResource(R.string.about_made_in),style=MaterialTheme.typography.bodySmall,color=Muted)
        Text(stringResource(R.string.about_open_source),style=MaterialTheme.typography.bodyMedium)
        Text(stringResource(R.string.about_services),style=MaterialTheme.typography.bodySmall,color=Muted)
        Text(stringResource(R.string.about_satellite),style=MaterialTheme.typography.bodySmall,color=Muted)
        Text(stringResource(R.string.map_data_credits),style=MaterialTheme.typography.titleSmall)
        TextButton(onClick={context.openWebPage("https://www.openstreetmap.org/copyright")}){Text(stringResource(R.string.map_osm))}
        TextButton(onClick={context.openWebPage("https://openfreemap.org/")}){Text(stringResource(R.string.map_tiles))}
        TextButton(onClick={context.openWebPage("https://github.com/tilezen/joerd/blob/master/docs/attribution.md")}){Text(stringResource(R.string.map_terrain))}
        Text(stringResource(R.string.about_unaffiliated),style=MaterialTheme.typography.bodySmall,color=Muted)
        Spacer(Modifier.height(24.dp))
    }
}

@Composable private fun SettingsHeading(@StringRes title:Int) {
    Text(stringResource(title),style=MaterialTheme.typography.titleLarge,modifier=Modifier.semantics { heading() })
}

/** The whole row is one switch, so the label is as easy to tap as the control. */
@Composable fun SettingRow(title:String,subtitle:String,checked:Boolean,action:()->Unit) {
    Row(
        Modifier.fillMaxWidth().heightIn(min=48.dp).toggleable(value=checked,role=Role.Switch,onValueChange={action()}),
        verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(16.dp),
    ) {
        Column(Modifier.weight(1f)) {
            Text(title,style=MaterialTheme.typography.titleMedium)
            Text(subtitle,style=MaterialTheme.typography.bodySmall,color=Muted)
        }
        Switch(checked,onCheckedChange=null)
    }
}
@Composable private fun VoiceVolumeControl(volumePercent:Int,onVolumeChanged:(Int)->Unit) {
    var previewVolume by remember(volumePercent) { mutableIntStateOf(volumePercent) }
    val title=stringResource(R.string.settings_voice_volume)
    val valueDescription=stringResource(R.string.settings_voice_volume_value,previewVolume)
    val accent=MaterialTheme.colorScheme.primary
    Surface(
        modifier=Modifier.fillMaxWidth(),
        color=MaterialTheme.colorScheme.surfaceVariant,
        shape=RoundedCornerShape(16.dp),
    ) {
        Column(Modifier.padding(horizontal=16.dp,vertical=12.dp),verticalArrangement=Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically) {
                Icon(Icons.AutoMirrored.Filled.VolumeUp,null,tint=accent)
                Spacer(Modifier.width(12.dp))
                Text(title,modifier=Modifier.weight(1f),style=MaterialTheme.typography.titleMedium)
                Text(valueDescription,style=MaterialTheme.typography.titleSmall,color=accent)
            }
            Slider(
                value=previewVolume.toFloat(),
                onValueChange={previewVolume=it.roundToInt()},
                onValueChangeFinished={onVolumeChanged(previewVolume)},
                valueRange=VOICE_VOLUME_MIN_PERCENT.toFloat()..VOICE_VOLUME_MAX_PERCENT.toFloat(),
                steps=9,
                modifier=Modifier.semantics {
                    contentDescription=title
                    stateDescription=valueDescription
                },
                colors=SliderDefaults.colors(
                    thumbColor=accent,
                    activeTrackColor=accent,
                    inactiveTrackColor=Muted.copy(alpha=.35f),
                ),
            )
        }
    }
}
