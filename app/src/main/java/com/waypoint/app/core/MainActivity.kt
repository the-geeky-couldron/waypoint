package com.waypoint.app

import androidx.compose.ui.platform.LocalResources
import com.waypoint.app.places.clearGoogleWebData
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.ExperimentalSharedTransitionApi
import androidx.compose.animation.SharedTransitionLayout
import androidx.compose.animation.SharedTransitionScope
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween

import android.Manifest
import android.content.Intent
import android.hardware.display.DisplayManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import androidx.appcompat.app.AppCompatActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import java.util.Locale
import kotlin.math.ceil
import kotlin.math.roundToInt
import kotlinx.coroutines.launch
import kotlinx.coroutines.delay
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.currentCoroutineContext
import com.waypoint.app.places.NearbyPlace
import com.waypoint.app.places.NearbyCategory
import com.waypoint.app.places.OfflinePlacesStore
import com.waypoint.app.places.VelaNearbyPlacesRepository
import com.waypoint.app.offline.OfflineMapArea
import com.waypoint.app.offline.OfflineMapDownloads
import com.waypoint.app.offline.OfflineMapAreaPicker
import com.waypoint.app.offline.OfflineMapsPanel

val Ink=Color(0xFF151815)
val Panel=Color(0xFF20241F)
val Cream=Color(0xFFF1F2E8)
val Muted=Color(0xFFAFB5A7)
val DisplayFont=FontFamily(Font(R.font.barlow_condensed_bold,FontWeight.Bold))
val WesternFont=FontFamily(Font(R.font.kirsty_regular),Font(R.font.kirsty_bold,FontWeight.Bold))
val WesternDisplayFont=FontFamily(Font(R.font.chinese_rocks_regular))
val GtaDisplayFont=FontFamily(Font(R.font.pricedown_black))
val PixelFont=FontFamily(Font(R.font.minecraft_seven))
val RetroPixelFont=FontFamily(Font(R.font.monocraft))
val BordaFont=FontFamily(Font(R.font.borda_regular),Font(R.font.borda_bold,FontWeight.Bold))
val StratumFont=FontFamily(Font(R.font.stratum2_regular),Font(R.font.stratum2_bold,FontWeight.Bold))
val WindlassFont=FontFamily(Font(R.font.windlass))
val FuturaCondensedFont=FontFamily(Font(R.font.futura_condensed_medium))
val TerminalFont=FontFamily(Font(R.font.share_tech_mono))
val TechnicalFont=FontFamily(Font(R.font.rajdhani))
val AtlasFont=FontFamily(Font(R.font.cinzel))
val PipBoyFont=FontFamily(Font(R.font.roboto_condensed))
val ReadingSerifFont=FontFamily(Font(R.font.libre_baskerville))
val SansFont=FontFamily(Font(R.font.noto_sans))
val OrbitFont=FontFamily(Font(R.font.orbitron))
val ViceFont=FontFamily(Font(R.font.yellowtail))
fun worldFont(world: World)=world.titleTypeface().family
private val AppTypography=Typography(
    displayLarge=Typography().displayLarge.copy(fontFamily=DisplayFont,fontWeight=FontWeight.Bold),
    displayMedium=Typography().displayMedium.copy(fontFamily=DisplayFont,fontWeight=FontWeight.Bold),
    headlineLarge=Typography().headlineLarge.copy(fontFamily=DisplayFont,fontWeight=FontWeight.Bold),
    headlineMedium=Typography().headlineMedium.copy(fontFamily=DisplayFont,fontWeight=FontWeight.Bold),
    titleLarge=Typography().titleLarge.copy(fontWeight=FontWeight.SemiBold)
)

class MainActivity : AppCompatActivity() {
    companion object {
        private var foregroundEntryCounter=0
        private var configurationRestartPending=false
        private var openingAnimationPlayed=false
    }
    private val controller get()=(application as WaypointApplication).navigation
    private var openingAnimationVisible by mutableStateOf(false)
    private var holidayThemeEnabled by mutableStateOf(true)
    private var destinationLaunch by mutableIntStateOf(0)
    private var foregroundEntry by mutableIntStateOf(0)
    private var questLaunch by mutableIntStateOf(0)
    private var updateLaunch by mutableIntStateOf(0)
    private var questId by mutableStateOf<String?>(null)
    private fun handleQuestIntent(intent: Intent?) {
        val uri = intent?.data
        if (intent?.action == "OPEN_QUEST" && uri?.scheme == "waypoint" && uri.host == "quest") {
            uri.lastPathSegment?.takeIf { runCatching { java.util.UUID.fromString(it).toString() == it }.getOrDefault(false) }?.let { questId = it; questLaunch++; setIntent(intent) }
        }
    }
    private val displayListener=object:DisplayManager.DisplayListener {
        override fun onDisplayAdded(displayId:Int)=Unit
        override fun onDisplayRemoved(displayId:Int)=Unit
        override fun onDisplayChanged(displayId:Int){updateDisplayRotation()}
    }
    private fun updateDisplayRotation() {
        val activeDisplay = window.decorView.display
            ?: if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) display
            else getSystemService(DisplayManager::class.java).getDisplay(android.view.Display.DEFAULT_DISPLAY)
        activeDisplay?.rotation?.let(controller::setDisplayRotation)
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState); enableEdgeToEdge()
        holidayThemeEnabled = isHolidayThemeUserEnabled(this)
        val openedFromLauncher = savedInstanceState == null &&
            intent?.action == Intent.ACTION_MAIN &&
            intent?.categories?.contains(Intent.CATEGORY_LAUNCHER) == true
        if (openedFromLauncher && !openingAnimationPlayed) {
            openingAnimationPlayed = true
            openingAnimationVisible = true
        }
        handleQuestIntent(intent)
        if(intent?.action==UpdateAlerts.OPEN_UPDATES)updateLaunch++
        val restorePending = savedInstanceState?.getBoolean("waypoint.pendingSharedDestination") == true
        if((savedInstanceState==null || restorePending && !controller.hasPendingNavigationImport()) && controller.handleNavigationIntent(intent)) destinationLaunch++
        setContent {
            val state by controller.state.collectAsStateWithLifecycle()
            MapThemeClock(state.mapTheme) {
                HolidayThemeClock(userEnabled = holidayThemeEnabled) {
                    LaunchedEffect(state.navigating) { if(state.navigating) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) }
                    Box(Modifier.fillMaxSize()) {
                        WaypointApp(
                            controller, state, destinationLaunch, foregroundEntry, questId, questLaunch, updateLaunch,
                            onToggleHolidayTheme = { enabled ->
                                holidayThemeEnabled = enabled
                                setHolidayThemeUserEnabled(this@MainActivity, enabled)
                            },
                        )
                        if (openingAnimationVisible) {
                            WaypointOpeningScreen(onFinished = { openingAnimationVisible = false })
                        }
                    }
                }
            }
        }
    }
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleQuestIntent(intent)
        if(intent.action==UpdateAlerts.OPEN_UPDATES) { updateLaunch++;setIntent(intent) }
        if (controller.handleNavigationIntent(intent)) {
            // Keep the last validated proposal as the restore source while its dialog is open.
            setIntent(intent)
            destinationLaunch++
        }
    }
    override fun onSaveInstanceState(outState: Bundle) {
        outState.putBoolean("waypoint.pendingSharedDestination",controller.hasPendingNavigationImport())
        super.onSaveInstanceState(outState)
    }
    override fun onStart() { super.onStart();if(configurationRestartPending)configurationRestartPending=false else foregroundEntryCounter++;foregroundEntry=foregroundEntryCounter;getSystemService(DisplayManager::class.java).registerDisplayListener(displayListener,null); updateDisplayRotation(); controller.setVisible(true);(application as WaypointApplication).updater.checkOnLaunch();(application as WaypointApplication).quests.refresh() }
    override fun onStop() { configurationRestartPending=isChangingConfigurations;getSystemService(DisplayManager::class.java).unregisterDisplayListener(displayListener);controller.setVisible(false); val navState=controller.state.value; HolidayIconManager.syncAndSchedule(applicationContext,navigating=navState.navigating,carConnected=navState.carConnected); super.onStop() }
}

@OptIn(ExperimentalMaterial3Api::class,ExperimentalSharedTransitionApi::class)
@Composable
fun WaypointApp(controller: NavigationController,state: NavState,destinationLaunch:Int=0,foregroundEntry:Int=0,openQuestId:String?=null,questLaunch:Int=0,updateLaunch:Int=0,onToggleHolidayTheme:(Boolean)->Unit={}) {
    val context=LocalContext.current
    val application=context.applicationContext as WaypointApplication
    val updater=application.updater
    val offlineMapDownloads=remember(context.applicationContext) { OfflineMapDownloads(context.applicationContext) }
    val offlineMapState by offlineMapDownloads.state.collectAsStateWithLifecycle()
    var tab by rememberSaveable { mutableIntStateOf(0) }
    val worldsStateHolder=rememberSaveableStateHolder()
    var questSeed by remember { mutableStateOf<Place?>(null) }
    var pendingQuestId by rememberSaveable { mutableStateOf<String?>(null) }
    var questEntry by rememberSaveable { mutableIntStateOf(0) }
    val questSnapshot by application.quests.state.collectAsStateWithLifecycle()
    val questPins=remember(questSnapshot.quests) { questMapPins(questSnapshot.quests) }
    var externalPlace by remember { mutableStateOf<Place?>(null) }
    var transitFor by remember { mutableStateOf<Place?>(null) }
    val transitPlanner = remember { TransitousPlanner() }
    val uiScope = rememberCoroutineScope()
    var landing by rememberSaveable { mutableStateOf(controller.shouldShowLanding()) }
    val welcomeVisible=landing && !state.navigating
    var whatsNewVisible by rememberSaveable { mutableStateOf(application.shouldShowWhatsNew()) }
    val bundledReleaseNotes=remember { application.bundledReleaseNotes() }
    LaunchedEffect(destinationLaunch){if(destinationLaunch>0 && !controller.shouldShowLanding()){controller.markMapOpened();landing=false}}
    var search by rememberSaveable { mutableStateOf(false) }
    var nearbyOpen by rememberSaveable { mutableStateOf(false) }
    var nearbyCenter by remember { mutableStateOf<Coordinate?>(null) }
    var nearbyCenterIsExplicit by remember { mutableStateOf(false) }
    var nearbyResults by remember { mutableStateOf<List<NearbyPlace>>(emptyList()) }
    var nearbySelectedPlace by remember { mutableStateOf<NearbyPlace?>(null) }
    val privacyPreferences = remember(context) { context.getSharedPreferences("waypoint-privacy", android.content.Context.MODE_PRIVATE) }
    var googleWebLookupsEnabled by remember(privacyPreferences) {
        mutableStateOf(privacyPreferences.getBoolean("google-place-details", false))
    }
    var commonsPlacePhotosEnabled by remember(privacyPreferences) {
        mutableStateOf(privacyPreferences.getBoolean("commons-place-photos", false))
    }
    fun setGoogleWebLookupsEnabled(enabled: Boolean) {
        googleWebLookupsEnabled = enabled
        privacyPreferences.edit().putBoolean("google-place-details", enabled).apply()
        if (!enabled) clearGoogleWebData()
    }
    fun setCommonsPlacePhotosEnabled(enabled: Boolean) {
        commonsPlacePhotosEnabled = enabled
        privacyPreferences.edit().putBoolean("commons-place-photos", enabled).apply()
    }
    LaunchedEffect(state.carConnected,tab) { if (state.carConnected && tab == 3) tab = 0 }
    LaunchedEffect(questLaunch) { if (questLaunch > 0 && !controller.isDriving) { landing=false;tab=3;questEntry++;questSeed=null;pendingQuestId=openQuestId } }
    LaunchedEffect(state.sharedImportError) { if (state.sharedImportError) { landing=false;search=true;controller.dismissSharedImportError() } }
    var settings by rememberSaveable { mutableStateOf(false) }
    var offlineMapsPage by rememberSaveable { mutableStateOf(false) }
    var offlineAreaPicking by rememberSaveable { mutableStateOf(false) }
    val resources=LocalResources.current
    var offlineAreaName by rememberSaveable { mutableStateOf(resources.getString(R.string.offline_default_name)) }
    var visibleMapArea by remember { mutableStateOf<OfflineMapArea?>(null) }
    var browseMapCamera by remember { mutableStateOf<Pair<Coordinate, Double>?>(null) }
    LaunchedEffect(nearbyOpen, browseMapCamera?.first, state.fix, nearbyCenterIsExplicit) {
        if (nearbyOpen && !nearbyCenterIsExplicit) {
            nearbyCenter = browseMapCamera?.first ?: state.fix ?: PreviewCenter
        }
    }
    var mapBrowsePlaces by remember { mutableStateOf<List<NearbyPlace>>(emptyList()) }
    var lastMapPlacesCenter by remember { mutableStateOf<Coordinate?>(null) }
    val mapPreferences = remember(context) { context.getSharedPreferences("waypoint-map", android.content.Context.MODE_PRIVATE) }
    var mapPlacePinsEnabled by remember(mapPreferences) {
        mutableStateOf(mapPreferences.getBoolean("open-place-pins", true))
    }
    val mapPlacesRepository = remember(context.applicationContext) {
        VelaNearbyPlacesRepository(offlinePlaces = OfflinePlacesStore(context.applicationContext))
    }
    var offlineIncludePlaces by rememberSaveable { mutableStateOf(true) }
    fun setMapPlacePinsEnabled(enabled: Boolean) {
        mapPlacePinsEnabled = enabled
        mapPreferences.edit().putBoolean("open-place-pins", enabled).apply()
    }
    LaunchedEffect(updateLaunch) { if(updateLaunch>0 && !controller.isDriving) { landing=false;settings=true } }
    var feedbackOpen by rememberSaveable { mutableStateOf(false) }
    var clearConfirm by remember { mutableStateOf(false) }
    var endTripConfirm by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(state.navigating) { if(!state.navigating) endTripConfirm=false }
    var steps by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(
        browseMapCamera?.first, browseMapCamera?.second, mapPlacePinsEnabled, nearbyOpen,
        state.navigating, state.routing, state.selected, tab, search, settings, steps, welcomeVisible, state.carConnected,
    ) {
        val camera = browseMapCamera
        if (!mapPlacePinsEnabled || state.navigating || state.routing ||
            tab != 0 || search || settings || steps || welcomeVisible || state.carConnected || camera == null) {
            mapBrowsePlaces = emptyList()
            return@LaunchedEffect
        }
        // Let the Nearby sheet own the map symbols while it is open.
        if (nearbyOpen) return@LaunchedEffect
        val (center, zoom) = camera
        if (zoom < 13.6) return@LaunchedEffect
        val previous = lastMapPlacesCenter
        if (previous != null && mapBrowsePlaces.isNotEmpty() && distance(previous, center) < 1_600.0) {
            return@LaunchedEffect
        }
        delay(380)
        try {
            val places = mapPlacesRepository.nearby(center, NearbyCategory.ALL)
            currentCoroutineContext().ensureActive()
            mapBrowsePlaces = places
            lastMapPlacesCenter = center
        } catch (error: CancellationException) {
            throw error
        } catch (_: Exception) { /* Keep the last successful place results while offline. */ }
    }
    var mapError by remember { mutableStateOf<String?>(null) }
    var mapBounds by remember { mutableStateOf(Rect.Zero) }
    var routeHeaderBounds by remember { mutableStateOf(Rect.Zero) }
    var routePanelBounds by remember { mutableStateOf(Rect.Zero) }
    var permissionDenied by rememberSaveable { mutableStateOf(false) }
    var permissionRevision by remember { mutableIntStateOf(0) }
    var updatePromptDismissed by remember(foregroundEntry) { mutableStateOf(application.updatePromptDismissedAtForegroundEntry==foregroundEntry) }
    var pendingRelease by remember { mutableStateOf<ReleaseUpdate?>(null) }
    val updateStatus by updater.state.collectAsStateWithLifecycle()
    LaunchedEffect(updateStatus) {
        when (val status=updateStatus) {
            is UpdateStatus.Available -> pendingRelease=status.release
            is UpdateStatus.Downloading -> pendingRelease=status.release
            is UpdateStatus.Ready -> pendingRelease=status.release
            UpdateStatus.Current -> pendingRelease=null
            else -> Unit
        }
    }
    val hasOnboardingLocationPermission=remember(permissionRevision,state.gpsStatus,foregroundEntry){controller.hasLocationPermission()}
    LaunchedEffect(welcomeVisible,tab,search,settings,steps) {
        controller.setHeadingUiVisible(settings || (!welcomeVisible && tab==0 && !search && !steps))
    }

    val snackbar=remember { SnackbarHostState() }
    LaunchedEffect(settings,offlineMapsPage) { if(settings && offlineMapsPage) offlineMapDownloads.refresh() }
    var pageSystemBarSurface by remember { mutableStateOf<Color?>(null) }
    val navigationScope=rememberCoroutineScope()
    fun selectTab(destination:Int) {
        if(destination==3 && controller.state.value.carConnected) {
            navigationScope.launch { snackbar.showSnackbar(resources.getString(R.string.quests_car_blocked)) }
        } else tab=destination
    }
    fun removeSaved(place: Place) {
        val index=controller.removeSaved(place)
        if(index>=0) navigationScope.launch {
            snackbar.currentSnackbarData?.dismiss()
            val result=snackbar.showSnackbar(resources.getString(R.string.place_removed,place.name),
                resources.getString(R.string.quest_undo),duration=SnackbarDuration.Long)
            if(result==SnackbarResult.ActionPerformed) controller.restoreSaved(place,index)
        }
    }
    val permissions=rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        permissionDenied=!controller.hasLocationPermission()
        permissionRevision++
        if(controller.hasLocationPermission()) controller.enableLocation() else controller.permissionDenied()
    }
    val notificationPermission=rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { }
    // True when the map has been panned away from the user (or guidance follow is paused).
    var awayFromUser by remember { mutableStateOf(false) }
    fun locate() {
        when(locateAction(controller.hasLocationPermission(),state.fix!=null,state.gpsReady,awayFromUser)) {
            LocateAction.REQUEST_PERMISSION -> {
                controller.recenter()
                permissions.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION,Manifest.permission.ACCESS_COARSE_LOCATION))
            }
            LocateAction.ENABLE_GPS -> { controller.enableLocation();controller.recenter() }
            LocateAction.RECENTRE -> controller.recenter()
            LocateAction.NONE -> Unit
        }
    }
    fun openNearby(center: Coordinate? = null) {
        nearbyCenterIsExplicit = center != null
        nearbyCenter = center ?: browseMapCamera?.first ?: state.fix ?: PreviewCenter
        nearbyOpen = true
    }
    fun closeNearby() { nearbyOpen=false;nearbySelectedPlace=null;nearbyCenterIsExplicit=false;nearbyCenter=null }
    fun choose(place: Place) { controller.markMapOpened();controller.select(place); search=false;closeNearby();tab=0;landing=false }
    val showWhatsNew=whatsNewVisible && !welcomeVisible && !state.navigating && state.selected==null && state.pendingSharedDestination==null &&
        tab==0 && !search && !nearbyOpen && !settings && !steps
    val showUpdatePrompt=pendingRelease!=null && !updatePromptDismissed && !whatsNewVisible && !welcomeVisible && !state.navigating && state.selected==null && state.pendingSharedDestination==null &&
        tab==0 && !search && !nearbyOpen && !settings && !steps
    val holiday=LocalHolidayTheme.current
    val holidayPalette=holiday.palette
    val shellBg=if(holiday.isActive)holidayPalette.page else Ink
    val shellPanel=if(holiday.isActive)holidayPalette.surface else Panel
    val shellAccent=holidayPalette.accent
    MaterialTheme(colorScheme=darkColorScheme(primary=shellAccent,onPrimary=shellBg,primaryContainer=shellAccent.copy(alpha=0.18f),onPrimaryContainer=shellAccent,
        background=shellBg,surface=shellBg,surfaceVariant=shellPanel,onSurface=holidayPalette.paper,onSurfaceVariant=holidayPalette.muted,outline=holidayPalette.outline,secondary=shellAccent,
        secondaryContainer=shellAccent.copy(alpha=.18f),onSecondaryContainer=holidayPalette.paper),typography=AppTypography) {
        UpdateAlertPermissions(application.updateAlerts,ready=!welcomeVisible && !showWhatsNew && !showUpdatePrompt && !settings && !search && tab==0 && !state.navigating && !state.carConnected && state.pendingSharedDestination==null)
        val back=backTarget(offlineAreaPicking,search,nearbyOpen,feedbackOpen,offlineMapsPage,settings,steps,tab!=0,
            destination=!welcomeVisible && state.selected!=null,navigating=state.navigating)
        fun goBack() {
            when(back) {
                BackTarget.AREA_PICKER->{offlineAreaPicking=false;settings=true;offlineMapsPage=true}
                BackTarget.SEARCH->search=false
                BackTarget.NEARBY->closeNearby()
                BackTarget.FEEDBACK->feedbackOpen=false
                BackTarget.OFFLINE_MAPS->offlineMapsPage=false
                BackTarget.SETTINGS->settings=false
                BackTarget.STEPS->steps=false
                BackTarget.TAB->tab=0
                BackTarget.END_TRIP_PROMPT->endTripConfirm=true
                BackTarget.ROUTE_PREVIEW->controller.clearDestination()
                BackTarget.NONE->Unit
            }
        }
        BackHandler(back!=BackTarget.NONE) { goBack() }
        LaunchedEffect(state.message) { state.message?.let{snackbar.showSnackbar(it);controller.dismissMessage()} }
        CompositionLocalProvider(LocalPageSystemBarSurface provides { pageSystemBarSurface=it }) {
        BoxWithConstraints(Modifier.fillMaxSize().background(shellBg)) {
            val wide=maxWidth>=600.dp
            val landscape=maxWidth>maxHeight
            val compactHeight=maxHeight<500.dp
            val density=LocalDensity.current
            val largeText=density.fontScale>1.3f
            val adaptivePreview=state.selected!=null && !state.navigating && (compactHeight || landscape || largeText)
            val mapContentWidth=maxWidth-(if(wide && !state.navigating && !welcomeVisible)80.dp else 0.dp)
            // Leave at least 300 dp for the map after the navigation rail.
            val sidePreviewWidth=if(adaptivePreview && landscape && wide && mapContentWidth>=600.dp)
                minOf(if(density.fontScale>=1.75f)420.dp else 360.dp,mapContentWidth-300.dp) else null
            val sidePreview=sidePreviewWidth!=null
            val edge=with(density){28.dp.toPx()}
            val systemBottom=WindowInsets.navigationBars.getBottom(density)
            val routeInsets=if(sidePreview && !mapBounds.isEmpty && !routePanelBounds.isEmpty) {
                MapViewportInsets(edge.roundToInt(),edge.roundToInt(),
                    (mapBounds.right-routePanelBounds.left+edge).coerceAtLeast(edge).roundToInt(),(systemBottom+edge).roundToInt())
            } else if(!adaptivePreview && state.selected!=null && !state.navigating && !mapBounds.isEmpty && !routeHeaderBounds.isEmpty && !routePanelBounds.isEmpty) {
                val top=(routeHeaderBounds.bottom-mapBounds.top+edge).coerceAtLeast(edge)
                val right=if(compactHeight)(mapBounds.right-routePanelBounds.left+edge).coerceAtLeast(edge) else edge
                val bottom=if(compactHeight)systemBottom+edge else (mapBounds.bottom-routePanelBounds.top+edge).coerceAtLeast(edge)
                // Fit the clear middle of the portrait route preview.
                if(top+bottom<mapBounds.height-32 && edge+right<mapBounds.width-32)
                    MapViewportInsets(edge.roundToInt(),top.roundToInt(),right.roundToInt(),bottom.roundToInt())
                else null
            } else null
            val scaleInsets=when {
                routeInsets!=null -> routeInsets
                state.navigating && !landscape && !mapBounds.isEmpty &&
                    !routeHeaderBounds.isEmpty && !routePanelBounds.isEmpty -> {
                    val top=(routeHeaderBounds.bottom-mapBounds.top+edge).coerceAtLeast(0f)
                    val bottom=(mapBounds.bottom-routePanelBounds.top+edge).coerceAtLeast(0f)
                    if(top+bottom+with(density){80.dp.toPx()}<mapBounds.height)
                        MapViewportInsets(0,top.roundToInt(),0,bottom.roundToInt())
                    else null
                }
                else -> null
            }
            val scaleFits=scaleInsets==null || mapBounds.isEmpty ||
                (mapBounds.height-scaleInsets.top-scaleInsets.bottom>with(density){72.dp.toPx()} &&
                    mapBounds.width-scaleInsets.left-scaleInsets.right>
                        with(density){(if(compactHeight)160.dp else 180.dp).toPx()})
            val scaleVisible=tab==0 && !welcomeVisible && !search && !nearbyOpen && !settings && !steps && !offlineAreaPicking && !state.navigating && scaleFits &&
                (!adaptivePreview || sidePreview) &&
                (state.selected==null || scaleInsets!=null || state.navigating && landscape)
            Row(Modifier.fillMaxSize()) {
                if(wide && !state.navigating && !welcomeVisible) NavigationRail(containerColor=shellBg,modifier=Modifier.statusBarsPadding()) {
                    if(!compactHeight) { Spacer(Modifier.height(16.dp));Icon(Icons.Default.Navigation,"Waypoint",tint=shellAccent);Spacer(Modifier.height(32.dp)) }
                    listOf(stringResource(R.string.nav_map) to Icons.Default.Map,stringResource(R.string.nav_worlds) to Icons.Default.Layers,stringResource(R.string.nav_saved) to Icons.Default.BookmarkBorder,stringResource(R.string.nav_quests) to Icons.Default.Assignment).forEachIndexed { i,(name,icon)->
                        val artworkIcon=when(i) { 1 -> R.drawable.waypoint_worlds; 2 -> R.drawable.waypoint_bookmark; else -> null }
                        NavigationRailItem(selected=tab==i,onClick={selectTab(i)},icon={
                            if(artworkIcon!=null) Icon(painterResource(artworkIcon),name) else Icon(icon,name)
                        },label={Text(name)})
                    }
                }
                Scaffold(modifier=Modifier.weight(1f).withReadyWindowInsets(),snackbarHost={if(!settings)SnackbarHost(snackbar)},contentWindowInsets=WindowInsets(0),bottomBar={
                    if(!wide && !state.navigating && !welcomeVisible) HudNavigationBar(state.world,tab,{selectTab(it)})
                }) { padding ->
                    Box(Modifier.fillMaxSize().padding(padding).consumeWindowInsets(padding)) {
                        // Keep the native map alive when switching destinations; hide other screens above it.
                        if(!welcomeVisible) WorldMap(
                            state,{choose(it)},{mapError=it},Modifier.fillMaxSize().onGloballyPositioned{mapBounds=it.boundsInRoot()},
                            active=tab==0 && !search && !settings && !steps,routeInsets=routeInsets,onAwayFromUser={awayFromUser=it},
                            onSelectRoute={ index -> if(state.navigating)controller.switchToAlternate(index) else controller.selectRouteOption(index) },
                            showScaleBar=scaleVisible,scaleBarInsets=scaleInsets,
                            nearbyPlaces=if(nearbyOpen) nearbyResults else mapBrowsePlaces.take(
                                when {
                                    (browseMapCamera?.second ?: 15.2) < 13.6 -> 0
                                    (browseMapCamera?.second ?: 15.2) < 14.5 -> 4
                                    (browseMapCamera?.second ?: 15.2) < 15.5 -> 8
                                    (browseMapCamera?.second ?: 15.2) < 16.5 -> 14
                                    (browseMapCamera?.second ?: 15.2) < 18.0 -> 24
                                    else -> 36
                                }
                            ),
                            questPins=questPins,
                            onQuestPins={ ids ->
                                if(!state.carConnected) { pendingQuestId=questToOpen(ids);questSeed=null;questEntry++ }
                                selectTab(3)
                            },
                            onVisibleMapArea={ visibleMapArea=it },
                            onBrowseMapCamera={ center, zoom -> browseMapCamera=center to zoom },
                            onNearbyPlaceClick={ place ->
                                nearbySelectedPlace=place
                                openNearby(place.point)
                                search=false
                                tab=0
                                landing=false
                            },
                        )
                        Box(Modifier.fillMaxWidth().height(36.dp).background(Brush.verticalGradient(listOf(Color.Black.copy(alpha=0.6f),Color.Transparent))))
                        if(!welcomeVisible && (tab==0 || state.navigating)) {
                            BoxWithConstraints(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding()) {
                                val overlayWidth=maxWidth
                                val overlayHeight=maxHeight
                                val atlasActions=AtlasActions({search=true},{tab=1},{tab=2},{settings=true},
                                    {locate()},controller::toggleTilt,controller::toggleVoice,
                                    {query->if(query.isBlank()){openNearby();tab=0}else{search=true;controller.search(query)}},awayFromUser=awayFromUser,
                                    toggleMapOrientation=controller::toggleMapOrientation)
                                if(offlineAreaPicking) {
                                    OfflineMapAreaPicker(
                                        area=visibleMapArea,
                                        name=offlineAreaName,
                                        includePlaces=offlineIncludePlaces,
                                        notice=offlineMapState.notice,
                                        onNameChange={offlineAreaName=it},
                                        onIncludePlacesChange={offlineIncludePlaces=it},
                                        onBack={offlineAreaPicking=false;settings=true;offlineMapsPage=true},
                                        onSave={
                                            visibleMapArea?.let { offlineMapDownloads.download(it,offlineAreaName,offlineIncludePlaces) }
                                            offlineAreaPicking=false;settings=true;offlineMapsPage=true
                                        },
                                        modifier=Modifier.fillMaxSize(),
                                    )
                                } else if(!state.navigating && state.selected==null) {
                                    GameAtlasChrome(state,atlasActions,Modifier.padding(bottom=if(landscape)0.dp else 48.dp))
                                    if(mapError!=null)Notice(mapError!!,Icons.Default.CloudOff)
                                } else if(adaptivePreview) {
                                    AdaptiveRoutePreview(state,
                                        modifier=Modifier.align(if(sidePreview)Alignment.CenterEnd else Alignment.Center)
                                            .then(if(sidePreview)Modifier.width(sidePreviewWidth) else Modifier.fillMaxWidth())
                                            .fillMaxHeight()
                                            .onGloballyPositioned { routePanelBounds=it.boundsInRoot() },
                                        onBack=controller::clearDestination,onSettings={settings=true},onMode=controller::changeMode,
                                        onLocate=::locate,onSave={controller.toggleSaved(state.selected!!)},
                                        onRetry={controller.requestRoute()},onStart={
                                            controller.startNavigation()
                                            if(Build.VERSION.SDK_INT>=33)notificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
                                        },onSteps={steps=true},
                                        onSelectRoute=controller::selectRouteOption,
                                        onQuest={if(!state.carConnected){questSeed=state.selected;questEntry++};selectTab(3)},
                                        onShare={externalPlace=state.selected},mapError=mapError,
                                        compactLandscape=sidePreview,onTransit={transitFor=state.selected})
                                } else if(state.navigating && landscape) {
                                    AtlasFrame(state.world)
                                    Column(Modifier.align(Alignment.TopStart)
                                        .width(minOf(400.dp,overlayWidth/2-16.dp))
                                        .onGloballyPositioned { routeHeaderBounds=it.boundsInRoot() }
                                        .padding(start=16.dp,top=12.dp)
                                        .heightIn(max=overlayHeight*0.5f)
                                        .verticalScroll(rememberScrollState()),
                                        verticalArrangement=Arrangement.spacedBy(8.dp)) {
                                        CompactLandscapeNavBanner(state,{steps=true},{selectTab(1)})
                                        CompactLandscapeSpeedReadout(state)
                                        when {
                                            mapError!=null -> Notice(mapError!!,Icons.Default.CloudOff)
                                            !state.gpsReady -> Notice(stringResource(state.gpsStatus),Icons.Default.GpsOff)
                                            state.routeError!=null -> Notice(stringResource(R.string.route_reroute_unavailable,state.routeError.orEmpty()),Icons.Default.CloudOff)
                                        }
                                    }
                                    Box(Modifier.align(Alignment.BottomEnd)
                                        .width(minOf(384.dp,overlayWidth/2-32.dp))
                                        .onGloballyPositioned { routePanelBounds=it.boundsInRoot() }
                                        .padding(end=16.dp,bottom=12.dp)) {
                                        CompactLandscapeNavFooter(state,{steps=true},{controller.stopNavigation()},
                                            controller::toggleVoice,atlasActions.locate,atlasActions.toggleMapOrientation,Modifier.fillMaxWidth())
                                    }
                                } else {
                                    AtlasFrame(state.world)
                                    SharedTransitionLayout {
                                        val sharedScope=this
                                        val navigationSurface=rememberSharedContentState("route-start-to-guidance")
                                        AnimatedContent(
                                            targetState=state.navigating,
                                            modifier=Modifier.fillMaxSize(),
                                            transitionSpec={fadeIn(tween(220,delayMillis=40)) togetherWith fadeOut(tween(160))},
                                            label="Route start to live guidance"
                                        ) { navigating ->
                                            val visibilityScope=this
                                            val routeEntryModifier=with(sharedScope) {
                                                Modifier.sharedBounds(
                                                    sharedContentState=navigationSurface,
                                                    animatedVisibilityScope=visibilityScope,
                                                    enter=fadeIn(tween(180)),
                                                    exit=fadeOut(tween(120)),
                                                    boundsTransform={ _,_ -> tween(420,easing=FastOutSlowInEasing) },
                                                    resizeMode=SharedTransitionScope.ResizeMode.RemeasureToBounds
                                                )
                                            }
                                            Box(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding()) {
                                                Column(Modifier.align(Alignment.TopStart).fillMaxWidth(if(compactHeight)0.5f else 1f).onGloballyPositioned{routeHeaderBounds=it.boundsInRoot()}.padding(16.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
                                                    if(navigating)ManeuverBanner(state,{steps=true},routeEntryModifier) else {
                                                        RoutePreviewHeader(state,controller::clearDestination,controller::changeMode)
                                                    }
                                                    if(mapError!=null)Notice(mapError!!,Icons.Default.CloudOff)
                                                    if(navigating && !state.gpsReady)Notice(stringResource(state.gpsStatus),Icons.Default.GpsOff)
                                                    if(navigating && state.routeError!=null)Notice(stringResource(R.string.route_reroute_unavailable,state.routeError.orEmpty()),Icons.Default.CloudOff)
                                                }
                                                Column(Modifier.align(if(compactHeight)Alignment.BottomEnd else Alignment.BottomCenter).fillMaxWidth(if(compactHeight)0.48f else 1f).onGloballyPositioned{routePanelBounds=it.boundsInRoot()}.padding(horizontal=if(navigating)0.dp else 16.dp).padding(bottom=if(navigating)0.dp else 12.dp).then(if(compactHeight)Modifier.heightIn(max=300.dp).verticalScroll(rememberScrollState()) else Modifier),verticalArrangement=Arrangement.spacedBy(10.dp)) {
                                                    if(navigating && awayFromUser) Box(Modifier.fillMaxWidth(),contentAlignment=Alignment.Center) { RecentrePill(state.world,atlasActions.locate) }
                                                    if(navigating) NavSideControls(state,controller::toggleVoice,atlasActions.locate,{selectTab(1)},atlasActions.toggleMapOrientation)
                                                    if(!navigating && !state.gpsReady) Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween,verticalAlignment=Alignment.Bottom) {
                                                        FixLabel(state,Modifier.weight(1f))
                                                        if(compactHeight) {
                                                            val locateDescription=stringResource(R.string.nav_use_location)
                                                            TextButton(onClick=atlasActions.locate,modifier=Modifier.heightIn(min=48.dp).background(hudPalette(state.world).panel,hudShape(state.world)).semantics{contentDescription=locateDescription}) {
                                                                Icon(Icons.Default.MyLocation,null,Modifier.size(18.dp),tint=hudPalette(state.world).foreground)
                                                                Spacer(Modifier.width(8.dp));Text(stringResource(R.string.nav_locate),fontFamily=PipBoyFont,fontSize=12.sp,color=hudPalette(state.world).foreground)
                                                            }
                                                        } else AtlasTool(state.world,Icons.Default.MyLocation,"Use my location",atlasActions.locate)
                                                    }
                                                    if(navigating) NavigationFooter(state,{steps=true},{controller.stopNavigation()})
                                                    else DestinationCard(state,{controller.toggleSaved(state.selected!!)},{controller.clearDestination()},{locate()},{controller.requestRoute()},{
                                                        controller.startNavigation()
                                                        if(Build.VERSION.SDK_INT>=33) notificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
                                                    },{steps=true},compact=compactHeight,
                                                        onSelectRoute=controller::selectRouteOption,
                                                        onQuest={if(!state.carConnected){questSeed=state.selected;questEntry++};selectTab(3)},onShare={externalPlace=state.selected},onTransit={transitFor=state.selected},
                                                        startActionModifier=routeEntryModifier)
                                                }
                                            }
                                        }
                                    }
                                }

                            }
                        }
                        if(welcomeVisible) ReferenceOnboarding(
                            initialWorld=state.world,
                            initialFavorites=if(controller.hasCompletedOnboarding()) controller.favoriteWorlds() else emptyList(),
                            hasLocationPermission=hasOnboardingLocationPermission,
                            permissionDenied=permissionDenied,
                            onComplete={chosen,favorites->controller.changeWorld(chosen);controller.completeOnboarding(favorites);landing=false},
                            onRequestLocation={
                                if(controller.hasLocationPermission()){controller.enableLocation();permissionRevision++}
                                else permissions.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION,Manifest.permission.ACCESS_COARSE_LOCATION))
                            },
                            onOpenAppSettings={context.openAppSettings()}
                        )
                        AnimatedContent(targetState=tab,modifier=Modifier.fillMaxSize(),
                            transitionSpec={(fadeIn(tween(180,delayMillis=40)) togetherWith fadeOut(tween(100))).using(null)},
                            label="Main destinations") { destination ->
                            when(destination) {
                                1 -> worldsStateHolder.SaveableStateProvider("worlds") {
                                    WorldsScreen(state.world,{controller.changeWorld(it);tab=0},{tab=0})
                                }
                                2 -> if(!state.navigating) SavedScreen(state,::choose,::removeSaved,{search=true},controller::renameSaved)
                                3 -> if(!state.navigating && !state.carConnected) QuestsScreen(state.world,application.quests,controller,state,pendingQuestId,questSeed,questEntry,::choose,{tab=0},{pendingQuestId=null;questSeed=null})
                                else -> Box(Modifier.fillMaxSize())
                            }
                        }
                        if(search) SearchScreen(state,
                            onQuery={ query ->
                                val isSharedLink=query.trim().startsWith("https:") || query.trim().startsWith("geo:")
                                if(googleWebLookupsEnabled && !isSharedLink) controller.updateSearchQuery(query) else controller.search(query)
                            },
                            onSelect=::choose,onBack={search=false},onMode=controller::changeMode,onSubmit=controller::submitSearch,
                            googleSuggestionsEnabled=googleWebLookupsEnabled,onFallbackSearch=controller::search)
                        // The reward card stays for several seconds. On a page it stands at the bottom, above the Quests page's
                        // Add button, so it covers neither the title bar nor the tabs. On the map, that place is full of tools.
                        Box(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().padding(12.dp)
                            .padding(bottom=if(tab==3)76.dp else 0.dp),contentAlignment=if(tab==0)Alignment.TopCenter else Alignment.BottomCenter) {
                            QuestCelebration(state.world,application.quests,
                                allowed=!welcomeVisible && !state.navigating && !state.carConnected && state.selected==null && !search && !settings && !showWhatsNew && state.pendingSharedDestination==null,
                                onOpen={tab=3})
                        }
                    }
                }
            }
            if (holiday.isActive && !state.navigating && !state.carConnected) {
                HolidayAmbientOverlay(
                    phase = holiday.effectivePhase,
                    intensity = if (tab == 0 && !welcomeVisible && !search && !settings) 0.72f else 1f,
                )
            }
            pageSystemBarSurface?.let { surface ->
                Box(Modifier.align(Alignment.TopStart).fillMaxWidth().windowInsetsTopHeight(WindowInsets.statusBars).background(surface))
            }
        }
        }
        if(settings) ModalBottomSheet(onDismissRequest={feedbackOpen=false;settings=false;offlineMapsPage=false},containerColor=shellBg) {
            // The sheet has its own window, so Back must be handled inside it to leave a sub-page first.
            BackHandler(feedbackOpen || offlineMapsPage) { goBack() }
            // Kept here so returning from a sub-page lands on the same row.
            val settingsScroll=rememberScrollState()
            Box {
            if(feedbackOpen) {
                FeedbackSheet(state.world,onBack={feedbackOpen=false},onLeaveApp={feedbackOpen=false;settings=false})
            } else if(offlineMapsPage) {
                OfflineMapsPanel(
                    state=offlineMapState,
                    canChooseArea=!state.navigating && state.selected==null,
                    onBack={offlineMapsPage=false},
                    onChooseArea={
                        offlineAreaName=resources.getString(R.string.offline_default_name)
                        offlineMapDownloads.clearNotice()
                        offlineAreaPicking=true;settings=false;offlineMapsPage=false
                    },
                    onPause=offlineMapDownloads::pause,
                    onResume=offlineMapDownloads::resume,
                    onDelete=offlineMapDownloads::delete,
                )
            } else {
            SettingsContent(state,controller,updater,offlineMapState.regions.size,googleWebLookupsEnabled,mapPlacePinsEnabled,
                onToggleHolidayTheme=onToggleHolidayTheme,
                onGoogleWebLookups=::setGoogleWebLookupsEnabled,
                onMapPlacePins=::setMapPlacePinsEnabled,
                onOfflineMaps={offlineMapsPage=true},
                onFeedback={feedbackOpen=true},
                onClearPlaces={clearConfirm=true},
                onMessage={message -> navigationScope.launch { snackbar.showSnackbar(message) }},
                scroll=settingsScroll)
            }
            SnackbarHost(snackbar,Modifier.align(Alignment.BottomCenter).navigationBarsPadding())
            }
        }
        if(nearbyOpen && !state.navigating && !state.carConnected) NearbyPlacesSheet(
            state = state,
            center = nearbyCenter,
            initialSelection = nearbySelectedPlace,
            googleEnabled = googleWebLookupsEnabled,
            commonsPhotosEnabled = commonsPlacePhotosEnabled,
            savedIds = state.saved.mapTo(hashSetOf()) { it.id },
            onGoogleEnabledChange = ::setGoogleWebLookupsEnabled,
            onCommonsPhotosEnabledChange = ::setCommonsPlacePhotosEnabled,
            onPlacesChanged = { nearbyResults = it },
            onSelect = { place -> nearbyOpen=false;choose(place.asWaypointPlace()) },
            onSave = { place -> controller.toggleSaved(place.asWaypointPlace()) },
            onLocate = ::locate,
            onClose = ::closeNearby,
            onSelectionDismissed = { nearbySelectedPlace=null },
        )
        if(showWhatsNew) WhatsNewDialog(bundledReleaseNotes) { application.markWhatsNewSeen();whatsNewVisible=false }
        if(showUpdatePrompt) UpdatePromptDialog(
            release=requireNotNull(pendingRelease),
            updater=updater,
            navigating=state.navigating,
                            onLater={updatePromptDismissed=true;application.updatePromptDismissedAtForegroundEntry=foregroundEntry},
        )
        val sharedDestination = state.pendingSharedDestination
        val sharedDestinationId = state.pendingSharedDestinationId
        if(sharedDestination!=null && !welcomeVisible && !state.navigating) AlertDialog(
            onDismissRequest={controller.dismissPendingNavigationImport(sharedDestinationId)},
            title={Text(stringResource(R.string.route_shared_title))},
            text={Column(verticalArrangement=Arrangement.spacedBy(8.dp)) {
                Text(sharedDestination.take(100),maxLines=2,overflow=TextOverflow.Ellipsis)
                state.pendingSharedCoordinates?.let { Text(stringResource(R.string.route_coordinates,it),style=MaterialTheme.typography.bodySmall,color=Muted) }
                Text(stringResource(R.string.route_shared_help),style=MaterialTheme.typography.bodyMedium)
            }},
            confirmButton={TextButton(onClick={search=false;tab=0;controller.acceptPendingNavigationImport(sharedDestinationId)}){Text(stringResource(R.string.route_shared_open))}},
            dismissButton={TextButton(onClick={controller.dismissPendingNavigationImport(sharedDestinationId)}){Text(stringResource(R.string.action_cancel))}},
        )
        transitFor?.let { place -> TransitSheet(place,state.fix,state.world,transitPlanner) { transitFor=null } }
        val externalMapError=stringResource(R.string.route_other_error)
        externalPlace?.let { place -> AlertDialog(onDismissRequest={externalPlace=null},title={Text(stringResource(R.string.route_other_title))},
            text={Text(stringResource(if(state.navigating)R.string.route_other_navigating else R.string.route_other_preview,place.name))},
            confirmButton={TextButton(onClick={
                externalPlace=null
                runCatching { NavigationSharing.open(context,place,state.mode) }.onSuccess { if(state.navigating)controller.stopNavigation() }
                    .onFailure { uiScope.launch { snackbar.showSnackbar(externalMapError) } }
            }){Text(stringResource(R.string.route_choose_app))}},dismissButton={TextButton(onClick={externalPlace=null}){Text(stringResource(R.string.action_cancel))}}) }
        if(endTripConfirm && state.navigating) AlertDialog(onDismissRequest={endTripConfirm=false},
            title={Text(stringResource(R.string.route_end_question))},text={Text(stringResource(R.string.route_end_help))},
            confirmButton={TextButton(onClick={endTripConfirm=false;controller.clearDestination()}){Text(stringResource(R.string.route_end_description))}},
            dismissButton={TextButton(onClick={endTripConfirm=false}){Text(stringResource(R.string.route_keep))}})
        if(clearConfirm) AlertDialog(onDismissRequest={clearConfirm=false},title={Text(stringResource(R.string.route_clear_title))},text={Text(stringResource(R.string.route_clear_help))},confirmButton={TextButton(onClick={controller.clearHistory();clearConfirm=false}){Text(stringResource(R.string.route_clear))}},dismissButton={TextButton(onClick={clearConfirm=false}){Text(stringResource(R.string.action_cancel))}})
        if(steps) ModalBottomSheet(onDismissRequest={steps=false},containerColor=Ink) {
            Text(stringResource(R.string.route_title),style=MaterialTheme.typography.headlineLarge,modifier=Modifier.padding(horizontal=24.dp))
            state.selected?.let { place -> TextButton(onClick={steps=false;externalPlace=place},modifier=Modifier.padding(horizontal=16.dp).heightIn(min=48.dp)) { Text(stringResource(R.string.route_open_other)) } }
            LazyColumn(Modifier.fillMaxWidth().padding(vertical=16.dp)) {
                items(state.route?.steps.orEmpty().drop(if(state.navigating)state.progress?.nextStep ?: 0 else 0)) { step ->
                    ListItem(headlineContent={Text(step.instruction)},supportingContent={Text(formatDistance(step.distance,state.imperial))},leadingContent={ManeuverGlyph(step,Modifier.size(32.dp),WaypointColors.accent,blocky=state.world.blockyArrows())},colors=ListItemDefaults.colors(containerColor=Ink))
                }
            }
        }
    }
}

@Composable fun Notice(text: String,icon: ImageVector) { Surface(color=Panel,shape=RoundedCornerShape(12.dp)) { Row(Modifier.padding(12.dp),horizontalArrangement=Arrangement.spacedBy(10.dp),verticalAlignment=Alignment.CenterVertically) { Icon(icon,null,Modifier.size(20.dp),tint=Color(0xFFFFCF89));Text(text,style=MaterialTheme.typography.bodySmall) } } }
fun maneuverIcon(step: Maneuver?): ImageVector = when { step==null->Icons.Default.North; step.type=="arrive"->Icons.Default.Flag; step.type.contains("roundabout")||step.type.contains("rotary")->Icons.Default.RoundaboutRight; step.modifier=="uturn"->if(step.uTurnRight)Icons.Default.UTurnRight else Icons.Default.UTurnLeft; step.modifier.contains("left")->Icons.Default.TurnLeft;step.modifier.contains("right")->Icons.Default.TurnRight;else->Icons.Default.Straight }

@Composable fun ManeuverBanner(state: NavState,onClick:()->Unit,modifier:Modifier=Modifier) = NavBanner(state,onClick,modifier)
@Composable fun NavigationFooter(state: NavState,onSteps:()->Unit,onStop:()->Unit) = NavBottomBar(state,onSteps,onStop)
private fun placeCategory(kind:String):Pair<ImageVector,Int> = when(kind.lowercase(Locale.ROOT)) {
    "restaurant","fast_food","ice_cream","food" -> Icons.Default.Restaurant to R.string.place_food
    "cafe","coffee_shop" -> Icons.Default.LocalCafe to R.string.place_cafe
    "bar","beer","pub" -> Icons.Default.LocalBar to R.string.place_drinks
    "lodging","hotel","hostel","guest_house" -> Icons.Default.Hotel to R.string.place_stay
    "fuel" -> Icons.Default.LocalGasStation to R.string.place_fuel
    "parking" -> Icons.Default.LocalParking to R.string.place_parking
    "shop","grocery","alcohol_shop" -> Icons.Default.Store to R.string.place_shop
    "attraction","art_gallery","castle","museum","library" -> Icons.Default.Explore to R.string.place_explore
    "hospital","pharmacy" -> Icons.Default.LocalHospital to R.string.place_health
    "park" -> Icons.Default.Park to R.string.place_park
    "atm" -> Icons.Default.AttachMoney to R.string.place_atm
    else -> Icons.Default.Place to R.string.place_generic
}
@OptIn(ExperimentalLayoutApi::class)
@Composable fun DestinationCard(state: NavState,onSave:()->Unit,onClose:()->Unit,onLocate:()->Unit,onRetry:()->Unit,onStart:()->Unit,onSteps:()->Unit,onSelectRoute:(Int)->Unit,compact:Boolean=false,onQuest:(()->Unit)?=null,onShare:(()->Unit)?=null,roomyActions:Boolean=false,onTransit:(()->Unit)?=null,startActionModifier:Modifier=Modifier) {
    val place=state.selected ?: return
    val palette=hudPalette(state.world)
    val (categoryIcon,categoryResource)=placeCategory(place.kind)
    val categoryLabel=stringResource(categoryResource)
    val detail=if(place.address==MAP_SELECTED_ADDRESS)stringResource(R.string.place_selected_map,categoryLabel) else place.address
    val expandedActions=roomyActions || LocalDensity.current.fontScale>1.3f
    Surface(color=palette.panel,contentColor=palette.foreground,shape=hudShape(state.world),border=hudBorder(state.world),
        modifier=Modifier.fillMaxWidth().animateContentSize(animationSpec=tween(280,easing=FastOutSlowInEasing))) {
        Column(Modifier.padding(if(compact)12.dp else 16.dp),verticalArrangement=Arrangement.spacedBy(if(compact)8.dp else 12.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically) {
                Surface(color=palette.accent.copy(alpha=.15f),shape=hudShape(state.world)) {Icon(categoryIcon,categoryLabel,Modifier.padding(10.dp).size(22.dp),tint=palette.accent)}
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) { Text(if(state.arrived)stringResource(R.string.route_arrived) else place.name,style=if(compact)MaterialTheme.typography.titleMedium else MaterialTheme.typography.titleLarge,maxLines=2,overflow=TextOverflow.Ellipsis);Text(if(state.arrived)place.name else detail,style=MaterialTheme.typography.bodySmall,color=palette.muted,maxLines=if(compact)1 else 2,overflow=TextOverflow.Ellipsis) }
                if(!expandedActions) DestinationActions(state,onSave,onQuest,onShare,false,onTransit)
            }
            if(expandedActions) DestinationActions(state,onSave,onQuest,onShare,true,onTransit)
            when {
                state.arrived -> Button(onClick=onClose,modifier=Modifier.fillMaxWidth()) { Text(stringResource(R.string.route_done)) }
                state.routing -> { LinearProgressIndicator(modifier=Modifier.fillMaxWidth());Text(stringResource(routeFindingLabel(state.mode)),style=MaterialTheme.typography.bodySmall,color=palette.muted) }
                state.routeError!=null -> { Text(state.routeError,style=MaterialTheme.typography.bodySmall,color=MaterialTheme.colorScheme.error);Button(onClick=onRetry,modifier=Modifier.fillMaxWidth()){Text(stringResource(R.string.route_retry))} }
                state.route!=null -> {
                    FlowRow(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(8.dp),verticalArrangement=Arrangement.spacedBy(4.dp)) {
                        Row(Modifier.align(Alignment.CenterVertically),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                            Icon(modeIcon(state.mode),null,tint=palette.muted,modifier=Modifier.size(20.dp))
                            Text("${ceil(state.route.seconds/60).toInt().coerceAtLeast(1)} min",style=MaterialTheme.typography.titleLarge,color=palette.accent)
                        }
                        Text("· ${formatDistance(state.route.meters,state.imperial)}",color=palette.muted,style=MaterialTheme.typography.bodyMedium,modifier=Modifier.align(Alignment.CenterVertically))
                        TextButton(onClick=onSteps,modifier=Modifier.align(Alignment.CenterVertically)){Text(stringResource(R.string.route_steps),color=palette.accent)}
                        if(onTransit!=null && !state.navigating) TextButton(onClick=onTransit,modifier=Modifier.align(Alignment.CenterVertically).heightIn(min=48.dp)){Icon(Icons.Default.DirectionsBus,null,Modifier.size(18.dp),tint=palette.accent);Spacer(Modifier.width(6.dp));Text(stringResource(R.string.transit_title),color=palette.accent)}
                    }
                    if(!state.navigating && state.routeOptions.size>1) {
                        RouteChipRow(state,onSelectRoute)
                    }
                    Button(onClick=onStart,enabled=state.gpsReady,
                        modifier=startActionModifier.fillMaxWidth().heightIn(min=if(compact)56.dp else 64.dp),
                        shape=hudShape(state.world),contentPadding=PaddingValues(horizontal=16.dp,vertical=10.dp)) {
                        Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(12.dp),verticalAlignment=Alignment.CenterVertically) {
                            Icon(Icons.Default.Navigation,null,Modifier.size(22.dp))
                            Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(1.dp)) {
                                Text(stringResource(if(state.gpsReady)R.string.route_start else R.string.route_waiting_gps),
                                    style=if(compact)MaterialTheme.typography.titleSmall else MaterialTheme.typography.titleMedium,
                                    fontWeight=FontWeight.Bold,maxLines=2,overflow=TextOverflow.Ellipsis)
                                if(!compact)Text(stringResource(if(state.gpsReady)R.string.route_ready else R.string.route_waiting_fix),
                                    style=MaterialTheme.typography.labelSmall,color=MaterialTheme.colorScheme.onPrimary.copy(alpha=.84f),
                                    maxLines=2,overflow=TextOverflow.Ellipsis)
                            }
                            Icon(Icons.AutoMirrored.Filled.ArrowForward,null,Modifier.size(18.dp))
                        }
                    }
                }
                else -> { Text(stringResource(when(state.mode){
                    TravelMode.CAR -> R.string.route_locate_car
                    TravelMode.MOTORCYCLE -> R.string.route_locate_motorcycle
                    TravelMode.BICYCLE -> R.string.route_locate_bicycle
                    TravelMode.WALK -> R.string.route_locate_walk
                }),style=MaterialTheme.typography.bodySmall,color=palette.muted);Button(onClick=onLocate,modifier=Modifier.fillMaxWidth()){Text(stringResource(R.string.route_gps))} }
            }
        }
    }
}

/** Route alternatives as one scrolling row of chips named by what differs, not "Route 1 / Route 2". */
@Composable private fun RouteChipRow(state:NavState,onSelect:(Int)->Unit) {
    val palette=hudPalette(state.world);val shape=hudShape(state.world)
    val routes=state.routeOptions
    val fastest=routes.minByOrNull{it.seconds};val shortest=routes.minByOrNull{it.meters}
    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        routes.forEachIndexed { index,route ->
            val selected=route===state.route
            val minutes=ceil(route.seconds/60).toInt().coerceAtLeast(1)
            val label=stringResource(when { route===fastest->R.string.route_fastest; route===shortest->R.string.route_shorter; else->R.string.route_alternative })
            val extra=if(fastest!=null && route!==fastest) ceil((route.seconds-fastest.seconds)/60).toInt() else 0
            val via=route.steps.filter{it.road.isNotBlank()}.maxByOrNull{it.distance}?.road
            val distance=formatDistance(route.meters,state.imperial)
            val description=stringResource(R.string.route_option_description,stringResource(R.string.route_option,index+1)+", "+label,stringResource(R.string.transit_minutes,minutes),distance)
            Column(Modifier.heightIn(min=56.dp).clip(shape)
                .background(if(selected)palette.accent.copy(alpha=.15f) else palette.panel.copy(alpha=.82f))
                .border(BorderStroke(1.dp,if(selected)palette.accent else palette.muted.copy(alpha=.45f)),shape)
                .selectable(selected=selected,onClick={onSelect(index)},role=Role.RadioButton)
                .semantics { contentDescription=description }
                .padding(horizontal=12.dp,vertical=8.dp),verticalArrangement=Arrangement.spacedBy(2.dp)) {
                Text(label,style=MaterialTheme.typography.titleSmall,fontWeight=FontWeight.Bold,color=palette.foreground)
                Text("$minutes min · $distance"+if(extra>0)" · +$extra min" else "",style=MaterialTheme.typography.bodySmall,color=palette.accent)
                if(via!=null)Text(stringResource(R.string.route_via,via),style=MaterialTheme.typography.bodySmall,color=palette.muted,maxLines=1,overflow=TextOverflow.Ellipsis,modifier=Modifier.widthIn(max=180.dp))
            }
        }
    }
}

@Composable private fun RouteOptionRow(world:World,route:RoadRoute,index:Int,selected:Boolean,imperial:Boolean,onClick:()->Unit) {
    val palette=hudPalette(world)
    val shape=hudShape(world)
    val road=route.steps.firstOrNull { it.road.isNotBlank() }?.road
    val description=stringResource(R.string.route_option_description,stringResource(R.string.route_option,index+1),stringResource(R.string.transit_minutes,ceil(route.seconds/60).toInt().coerceAtLeast(1)),formatDistance(route.meters,imperial))
    Row(
        Modifier.fillMaxWidth().heightIn(min=56.dp).clip(shape)
            .background(if(selected)palette.accent.copy(alpha=.15f) else palette.panel.copy(alpha=.82f))
            .border(BorderStroke(1.dp,if(selected)palette.accent else palette.muted.copy(alpha=.45f)),shape)
            .selectable(selected=selected,onClick=onClick,role=Role.RadioButton)
            .semantics { contentDescription=description }
            .padding(horizontal=8.dp,vertical=6.dp),
        verticalAlignment=Alignment.CenterVertically,
    ) {
        RadioButton(selected=selected,onClick=null,modifier=Modifier.size(48.dp),colors=RadioButtonDefaults.colors(
            selectedColor=palette.accent,unselectedColor=palette.muted,
        ))
        Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(2.dp)) {
            Text(stringResource(R.string.route_option,index+1),style=MaterialTheme.typography.titleSmall,fontWeight=FontWeight.Bold,color=palette.foreground)
            Text(road ?: stringResource(R.string.route_overview),style=MaterialTheme.typography.bodySmall,color=palette.muted,maxLines=1,overflow=TextOverflow.Ellipsis)
        }
        Spacer(Modifier.width(8.dp))
        Column(horizontalAlignment=Alignment.End) {
            Text("${ceil(route.seconds/60).toInt().coerceAtLeast(1)} min",style=MaterialTheme.typography.titleSmall,color=palette.accent)
            Text(formatDistance(route.meters,imperial),style=MaterialTheme.typography.bodySmall,color=palette.muted)
        }
    }
}

@Composable fun WorldsScreen(selected: World,onSelect:(World)->Unit,onClose:()->Unit) = HudLibrary(selected,onSelect,onClose)
