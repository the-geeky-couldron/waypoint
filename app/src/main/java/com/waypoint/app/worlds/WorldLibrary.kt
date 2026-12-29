package com.waypoint.app

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalView
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay

/** Browsing never changes the current map; preview and direct-use actions remain separate. */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable fun HudLibrary(selected: World, onSelect: (World) -> Unit, onClose: () -> Unit) {
    val navigation = (LocalContext.current.applicationContext as WaypointApplication).navigation
    var query by rememberSaveable { mutableStateOf("") }
    var filter by rememberSaveable { mutableStateOf("All") }
    var previewName by rememberSaveable { mutableStateOf<String?>(null) }
    var favorites by rememberSaveable { mutableStateOf(navigation.favoriteWorlds().map { it.name }) }
    // The preview replaces the catalogue's composition. Own its scroll state
    // here so previewing/applying a world cannot discard the user's position.
    val listState=rememberLazyListState()
    fun favorite(world: World) {
        favorites = if (world.name in favorites) favorites - world.name else favorites + world.name
        navigation.setFavoriteWorlds(favorites.mapNotNull { name -> World.entries.find { it.name == name } })
    }
    val preview = World.entries.find { it.name == previewName }
    if (preview != null) {
        BackHandler { previewName = null }
        QuestTheme(preview, adaptSystemBars = true) {
            Scaffold(topBar = { TopAppBar(title = { Text(stringResource(R.string.world_preview_title)) }, navigationIcon = { IconButton(onClick = { previewName = null }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, stringResource(R.string.world_back)) } },
                actions = { FavoriteWorldButton(preview, preview.name in favorites) { favorite(preview) } }) },
                bottomBar = { Surface { Box(Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
                    Button(onClick = { previewName = null; onSelect(preview) }, modifier = Modifier.widthIn(max = 680.dp).fillMaxWidth().heightIn(min = 52.dp), shape = hudShape(preview)) { Text(stringResource(R.string.world_use)) }
                } } }) { padding ->
                Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.TopCenter) {
                    Column(Modifier.widthIn(max = 760.dp).fillMaxSize().verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(20.dp)) {
                        WorldPreviewArtwork(preview, Modifier.fillMaxWidth().aspectRatio(1.5f))
                        Column(Modifier.padding(horizontal = 24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            Text(preview.title, style = MaterialTheme.typography.headlineMedium)
                            Text(preview.inspiration(), style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.primary)
                            Text(stringResource(preview.descriptionRes), style = MaterialTheme.typography.bodyLarge)
                            Text(stringResource(R.string.world_preview_place, preview.previewPlace().label), style = MaterialTheme.typography.bodySmall)
                            HorizontalDivider()
                            Text(stringResource(R.string.world_keep_progress), style = MaterialTheme.typography.bodyMedium)
                            Text("Maps © OpenFreeMap · OpenMapTiles · OpenStreetMap contributors", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            Spacer(Modifier.height(24.dp))
                        }
                    }
                }
            }
        }
        return
    }
    val worlds = World.entries.filter { world -> world.matchesGameQuery(query) && when (filter) {
        "Favourites" -> world.name in favorites
        "New" -> world in newWorlds
        else -> true
    } }
    Scaffold( containerColor = MaterialTheme.colorScheme.background, topBar = {
        TopAppBar(title = { Text(stringResource(R.string.nav_worlds)) }, navigationIcon = { IconButton(onClick = onClose) { Icon(Icons.AutoMirrored.Filled.ArrowBack, stringResource(R.string.quest_return_map)) } })
    }) { padding ->
        Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.TopCenter) {
            LazyColumn(Modifier.widthIn(max = 760.dp).fillMaxSize(), state=listState, contentPadding = PaddingValues(20.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
                item {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Text(stringResource(R.string.world_find_title), style = MaterialTheme.typography.headlineMedium)
                        Text(pluralStringResource(R.plurals.world_count_description, World.entries.size, World.entries.size), color = Muted)
                        OutlinedTextField(query, onValueChange = { query = it.take(100) }, label = { Text(stringResource(R.string.world_find_hint)) }, leadingIcon = { Icon(Icons.Default.Search, null) }, singleLine = true, modifier = Modifier.fillMaxWidth())
                        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            listOf("All" to R.string.world_filter_all, "Favourites" to R.string.world_filter_favourites, "New" to R.string.world_filter_new).forEach { (name, label) -> FilterChip(selected = filter == name, onClick = { filter = name }, label = { Text(stringResource(label)) }) }
                        }
                    }
                }
                if (worlds.isEmpty()) item {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Text(stringResource(if (filter == "Favourites" && query.isBlank()) R.string.world_favourites_empty_title else R.string.world_empty_title), style = MaterialTheme.typography.titleLarge)
                        Text(stringResource(if (filter == "Favourites" && query.isBlank()) R.string.world_favourites_empty else R.string.world_empty), color = Muted)
                        TextButton(onClick = { filter = "All"; query = "" }) { Text(stringResource(R.string.world_browse_all)) }
                    }
                }
                items(worlds, key = { it.name }) { world ->
                    val previewDescription = stringResource(R.string.world_preview_accessibility, world.title)
                    Surface(color = Panel, shape = RoundedCornerShape(12.dp), border = if (selected == world) BorderStroke(2.dp, WaypointColors.accent) else null) {
                        Column {
                            Column(
                                Modifier.fillMaxWidth()
                                    .clickable(role = Role.Button, onClick = { previewName = world.name })
                                    .semantics { contentDescription = previewDescription },
                            ) {
                                Box {
                                    WorldPreviewArtwork(world, Modifier.fillMaxWidth().height(180.dp))
                                    Surface(color = Ink, shape = RoundedCornerShape(24.dp), modifier = Modifier.align(Alignment.TopEnd).padding(8.dp)) {
                                        FavoriteWorldButton(world, world.name in favorites) { favorite(world) }
                                    }
                                    if (selected == world || world in newWorlds) Surface(color = Ink, shape = RoundedCornerShape(4.dp), modifier = Modifier.align(Alignment.BottomStart).padding(12.dp)) {
                                        Text(stringResource(if (selected == world) R.string.world_current else R.string.world_filter_new), color = Cream, style = MaterialTheme.typography.labelMedium, modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp))
                                    }
                                }
                                Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                    val gameIcon = waypointWorldCardArtworkFor(world)
                                    Image(painterResource(gameIcon ?: worldEmblemFor(world)), null,
                                        Modifier.size(40.dp).then(if (gameIcon != null) Modifier.clip(CircleShape) else Modifier),
                                        contentScale = if (gameIcon != null) ContentScale.Crop else ContentScale.Fit)
                                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                                        Text(world.title, fontFamily = worldFont(world), style = MaterialTheme.typography.titleLarge, color = Cream)
                                        Text(world.inspiration(), style = MaterialTheme.typography.bodySmall, color = Muted)
                                        Text(stringResource(R.string.world_preview_action), style = MaterialTheme.typography.labelLarge, color = WaypointColors.accent, fontWeight = FontWeight.SemiBold)
                                    }
                                    Icon(Icons.AutoMirrored.Filled.ArrowForward, null, tint = Cream)
                                }
                            }
                            Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp), horizontalArrangement = Arrangement.End) {
                                Button(onClick = { onSelect(world) }, modifier = Modifier.heightIn(min = 48.dp)) { Text(stringResource(R.string.world_use)) }
                            }
                        }
                    }
                }
                item { Text("Maps © OpenFreeMap · OpenMapTiles · OpenStreetMap contributors", style = MaterialTheme.typography.bodySmall, color = Muted) }
            }
        }
    }
}

@Composable private fun FavoriteWorldButton(world: World, favorite: Boolean, onClick: () -> Unit) {
    IconToggleButton(checked = favorite, onCheckedChange = { onClick() }) {
        Icon(if (favorite) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
            stringResource(if (favorite) R.string.world_remove_favourite else R.string.world_add_favourite, world.title))
    }
}

private const val INSETS_WAIT_MILLIS = 400L

/** Match the system-bar viewport before measuring restored lazy content. */
@Composable internal fun Modifier.withReadyWindowInsets(): Modifier {
    val view = LocalView.current
    val systemBars = WindowInsets.systemBars
    // Nothing reports that the two sources have come to agree, and with animations off they may never do so.
    // The page is held back only for a moment and never becomes empty again.
    var show by remember(view) { mutableStateOf(false) }
    LaunchedEffect(view) { delay(INSETS_WAIT_MILLIS); show = true;android.util.Log.w("WaypointInsets","after wait actual=${ViewCompat.getRootWindowInsets(view)?.getInsets(WindowInsetsCompat.Type.systemBars())}") }
    // A restored lazy list must not measure against the transient edge-to-edge
    // viewport before Android dispatches system bars: that clamps a bottom anchor
    // irreversibly. Read both inset sources during layout, Compose's own first: only its changes lay the page out again.
    return this.layout { measurable, constraints ->
        val top = systemBars.getTop(this)
        val bottom = systemBars.getBottom(this)
        val actual = ViewCompat.getRootWindowInsets(view)?.getInsets(WindowInsetsCompat.Type.systemBars())
        if (!show && (actual == null || top != actual.top || bottom != actual.bottom)) {
            android.util.Log.w("WaypointInsets","held compose=$top/$bottom actual=$actual attached=${view.isAttachedToWindow}")
            layout(constraints.maxWidth, constraints.maxHeight) {}
        } else {
            val child = measurable.measure(constraints)
            layout(child.width, child.height) { child.placeRelative(0, 0) }
        }
    }
}
