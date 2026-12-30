package com.waypoint.app

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.waypoint.app.places.GoogleMapSuggestResult
import com.waypoint.app.places.GoogleMapSuggestions
import com.waypoint.app.places.OfflinePlacesStore
import java.util.Locale
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext

@Composable fun SearchScreen(state: NavState,onQuery:(String)->Unit,onSelect:(Place)->Unit,onBack:()->Unit,onMode:(TravelMode)->Unit,onSubmit:()->Unit={onQuery(state.query)},googleSuggestionsEnabled:Boolean=false,onFallbackSearch:(String)->Unit=onQuery) {
    val keyboard=LocalSoftwareKeyboardController.current
    val context=LocalContext.current
    fun submit(){keyboard?.hide();onSubmit()}
    val palette=hudPalette(state.world)
    val suggestionProvider=remember { GoogleMapSuggestions() }
    val offlinePlaces=remember(context.applicationContext) { OfflinePlacesStore(context.applicationContext) }
    var liveSuggestions by remember { mutableStateOf(GoogleMapSuggestResult(emptyList(),emptyList())) }
    var offlineSuggestions by remember { mutableStateOf<List<Place>>(emptyList()) }
    var liveSuggestionsLoading by remember { mutableStateOf(false) }
    val originHolder=remember { arrayOf<Coordinate?>(null) }
    val origin=searchOrigin(originHolder[0],state.fix).also { originHolder[0]=it }
    val shownTerm=remember { arrayOf("") }
    LaunchedEffect(state.query,origin) {
        val term=state.query.trim()
        val near=origin ?: PreviewCenter
        // A move refreshes the list in place; only new text clears it.
        if(term!=shownTerm[0]) { shownTerm[0]=term;offlineSuggestions=emptyList() }
        if(term.length>=2) {
            delay(320)
            offlineSuggestions=withContext(Dispatchers.IO) { offlinePlaces.search(term,near) }
        }
    }
    LaunchedEffect(state.query, googleSuggestionsEnabled) {
        val term=state.query.trim()
        val sharedLink=term.startsWith("https:",true) || term.startsWith("geo:",true)
        val directCoordinates=Regex("^[+-]?[0-9.]+\\s*,\\s*[+-]?[0-9.]*\\s*(?:\\([^()]*\\))?$").matches(term)
        if(!googleSuggestionsEnabled || term.length<2 || sharedLink || directCoordinates) {
            liveSuggestions=GoogleMapSuggestResult(emptyList(),emptyList())
            liveSuggestionsLoading=false
            if(googleSuggestionsEnabled && directCoordinates) onFallbackSearch(term)
        } else {
            liveSuggestionsLoading=true
            delay(320)
            val center=state.fix
            liveSuggestions=if(center==null) GoogleMapSuggestResult(emptyList(),emptyList()) else try {
                suggestionProvider.suggest(term,center)
            } catch(e:CancellationException) { throw e }
            catch(_:Exception) { GoogleMapSuggestResult(emptyList(),emptyList()) }
            currentCoroutineContext().ensureActive()
            liveSuggestionsLoading=false
            if(liveSuggestions.places.isEmpty() && liveSuggestions.queries.isEmpty()) onFallbackSearch(term)
        }
    }
    val searchTerm=state.query.trim().lowercase(Locale.ROOT)
    val personalSuggestions=if(searchTerm.length<2) emptyList() else (state.recent+state.saved)
        .filter { it.name.lowercase(Locale.ROOT).contains(searchTerm) || it.address.lowercase(Locale.ROOT).contains(searchTerm) }
        .filterNot { saved -> offlineSuggestions.any { offline ->
            offline.id==saved.id || offline.name.equals(saved.name,true) && distance(offline.point,saved.point)<120.0
        } }
        .distinctBy { it.id }.take(6)
    val localSuggestions=(offlineSuggestions.take(6)+personalSuggestions).distinctBy { it.id }.take(12)
    val placeSuggestions=liveSuggestions.places.filterNot { suggestion ->
        localSuggestions.any { it.id==suggestion.id || it.name.equals(suggestion.name,true) && distance(it.point,suggestion.point)<120.0 }
    }
    Surface(color=palette.panel,contentColor=palette.foreground,modifier=Modifier.fillMaxSize()) { Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().imePadding()) {
        Row(Modifier.padding(12.dp),verticalAlignment=Alignment.CenterVertically) {
            IconButton(onClick=onBack){Icon(Icons.AutoMirrored.Filled.ArrowBack,stringResource(R.string.search_back))}
            OutlinedTextField(value=state.query,onValueChange={onQuery(it.take(NavigationSharing.MAX_INPUT))},label={Text(stringResource(R.string.search_place_address))},singleLine=true,keyboardOptions=KeyboardOptions(imeAction=ImeAction.Search),keyboardActions=KeyboardActions(onSearch={submit()}),modifier=Modifier.weight(1f),shape=hudShape(state.world),trailingIcon={if(state.query.isNotEmpty())IconButton(onClick={onQuery("")}){Icon(Icons.Default.Close,stringResource(R.string.search_clear))}},colors=OutlinedTextFieldDefaults.colors(focusedTextColor=palette.foreground,unfocusedTextColor=palette.foreground,cursorColor=palette.accent,focusedBorderColor=palette.accent,unfocusedBorderColor=palette.muted,focusedLabelColor=palette.accent,unfocusedLabelColor=palette.muted,focusedLeadingIconColor=palette.foreground,focusedTrailingIconColor=palette.foreground,unfocusedTrailingIconColor=palette.foreground))
        }
        Button(onClick={submit()},enabled=state.query.trim().length>=2,shape=hudShape(state.world),modifier=Modifier.fillMaxWidth().padding(horizontal=24.dp)) {
            Icon(painterResource(R.drawable.waypoint_search),null,Modifier.size(20.dp));Spacer(Modifier.width(8.dp));Text(stringResource(R.string.search_places))
        }
        ModeSegments(state.mode,onMode,state.world,Modifier.padding(horizontal=24.dp).fillMaxWidth())
        Text(stringResource(if(state.fix==null)R.string.search_offline_no_fix else R.string.search_offline),style=MaterialTheme.typography.bodySmall,color=palette.muted,modifier=Modifier.padding(horizontal=24.dp,vertical=12.dp))
        if(state.searchNote!=null)Text(state.searchNote,style=MaterialTheme.typography.bodySmall,color=palette.muted,modifier=Modifier.padding(horizontal=24.dp,vertical=8.dp))
        if(state.searching) LinearProgressIndicator(Modifier.fillMaxWidth().padding(horizontal=24.dp))
        if(state.searchError!=null) { Notice(state.searchError,Icons.Default.CloudOff);TextButton(onClick={submit()}){Text(stringResource(R.string.search_retry))} }
        LazyColumn {
            if(state.query.length<2) {
                item { Text(stringResource(if(state.recent.isEmpty())R.string.search_start else R.string.search_recent),style=MaterialTheme.typography.titleMedium,modifier=Modifier.padding(24.dp)) }
                items(state.recent,key={it.id}){PlaceRow(it,state,onSelect)}
                if(state.recent.isEmpty()) item { Text(stringResource(R.string.search_hint),color=palette.muted,style=MaterialTheme.typography.bodyMedium,modifier=Modifier.padding(horizontal=24.dp)) }
            } else {
                val hasGoogleSuggestions=googleSuggestionsEnabled && (placeSuggestions.isNotEmpty() || liveSuggestions.queries.isNotEmpty())
                if(googleSuggestionsEnabled) item {
                    Text(stringResource(R.string.search_google_privacy),style=MaterialTheme.typography.labelSmall,
                        color=palette.muted,modifier=Modifier.fillMaxWidth().padding(horizontal=24.dp,vertical=8.dp))
                }
                if(liveSuggestionsLoading && liveSuggestions.places.isEmpty() && liveSuggestions.queries.isEmpty()) item {
                    Text(stringResource(R.string.search_finding),style=MaterialTheme.typography.bodySmall,color=palette.muted,modifier=Modifier.padding(horizontal=24.dp,vertical=8.dp))
                }
                if(offlineSuggestions.isNotEmpty()) {
                    item { Text(stringResource(R.string.search_downloaded),style=MaterialTheme.typography.titleSmall,color=palette.accent,modifier=Modifier.padding(start=24.dp,top=8.dp,bottom=4.dp)) }
                    items(offlineSuggestions.take(6),key={"offline:${it.id}"}) { PlaceRow(it,state,onSelect) }
                }
                if(personalSuggestions.isNotEmpty()) {
                    item { Text(stringResource(R.string.search_your_places),style=MaterialTheme.typography.titleSmall,color=palette.accent,modifier=Modifier.padding(start=24.dp,top=8.dp,bottom=4.dp)) }
                    items(personalSuggestions,key={"local:${it.id}"}) { PlaceRow(it,state,onSelect) }
                }
                if(hasGoogleSuggestions) {
                    item { Text(stringResource(R.string.search_suggestions),style=MaterialTheme.typography.titleSmall,color=palette.accent,modifier=Modifier.padding(start=24.dp,top=8.dp,bottom=4.dp)) }
                    items(placeSuggestions,key={"google:${it.id}"}) { place ->
                        GoogleSuggestionRow(place,state,onSelect,{ onQuery(place.name) })
                    }
                    items(liveSuggestions.queries,key={"query:$it"}) { suggestion ->
                        ListItem(
                            headlineContent={Text(suggestion,maxLines=1,overflow=TextOverflow.Ellipsis)},
                            supportingContent={Text(stringResource(R.string.search_phrase),style=MaterialTheme.typography.bodySmall)},
                            leadingContent={Icon(Icons.Default.Search,null,tint=palette.accent)},
                            trailingContent={Icon(Icons.AutoMirrored.Filled.ArrowForward,stringResource(R.string.search_for,suggestion),tint=palette.muted)},
                            modifier=Modifier.clickable { onQuery(suggestion);submit() },
                            colors=hudPalette(state.world).let { ListItemDefaults.colors(containerColor=Color.Transparent,headlineColor=it.foreground,supportingColor=it.muted,trailingIconColor=it.muted) },
                        )
                    }
                }
                val fallbackResults=state.searchResults.filterNot { fallback ->
                    localSuggestions.any { it.id==fallback.id || it.name.equals(fallback.name,true) && distance(it.point,fallback.point)<120.0 } ||
                        hasGoogleSuggestions && placeSuggestions.any { it.id==fallback.id || it.name.equals(fallback.name,true) && distance(it.point,fallback.point)<120.0 }
                }
                if(fallbackResults.isNotEmpty() && hasGoogleSuggestions) item {
                    Text(stringResource(R.string.search_more),style=MaterialTheme.typography.titleSmall,color=palette.muted,modifier=Modifier.padding(start=24.dp,top=10.dp,bottom=4.dp))
                }
                items(fallbackResults,key={"fallback:${it.id}"}){PlaceRow(it,state,onSelect)}
                if(!liveSuggestionsLoading && !state.searching && localSuggestions.isEmpty() && placeSuggestions.isEmpty() && liveSuggestions.queries.isEmpty() && state.searchResults.isEmpty() && state.searchError==null && state.searchNote==null)
                    item{Text(stringResource(R.string.search_empty),modifier=Modifier.padding(24.dp),color=palette.muted)}
            }
        }
    } }
}

@Composable private fun GoogleSuggestionRow(place:Place,state:NavState,onSelect:(Place)->Unit,onFill:()->Unit) {
    val palette=hudPalette(state.world)
    val fillDescription=stringResource(R.string.search_fill_place,place.name)
    ListItem(
        headlineContent={Text(place.name,maxLines=1,overflow=TextOverflow.Ellipsis)},
        supportingContent={Text(place.address.ifBlank { stringResource(R.string.search_google_suggestion) },maxLines=1,overflow=TextOverflow.Ellipsis)},
        leadingContent={Icon(painterResource(R.drawable.waypoint_map_pin),null,Modifier.size(24.dp),tint=palette.accent)},
        trailingContent={IconButton(onClick=onFill,modifier=Modifier.size(48.dp).semantics { contentDescription=fillDescription }) {
            Icon(Icons.Default.ArrowUpward,stringResource(R.string.search_use_place,place.name),tint=palette.muted)
        }},
        modifier=Modifier.clickable { onSelect(place) },
        colors=ListItemDefaults.colors(containerColor=Color.Transparent,headlineColor=palette.foreground,supportingColor=palette.muted,trailingIconColor=palette.muted),
    )
}
/** Marks a place tapped on the map, which has no address of its own. Stored with saved places, so it never changes. */
internal const val MAP_SELECTED_ADDRESS="Selected on map"
@Composable internal fun placeAddress(place: Place): String =
    if(place.address==MAP_SELECTED_ADDRESS)stringResource(R.string.map_selected_place) else place.address
/** A place's name and address in the world's colours, changed only where they would be hard to read on [surface]. */
internal fun placeRowInk(palette: HudPalette,surface: Color): Pair<Color,Color> = questInk(palette.foreground,surface) to questInk(palette.muted,surface)

@Composable fun PlaceRow(place: Place,state: NavState,onSelect:(Place)->Unit,surface: Color=hudPalette(state.world).panel.copy(alpha=1f)) {
    val (nameInk,detailInk)=placeRowInk(hudPalette(state.world),surface)
    ListItem(headlineContent={Text(place.name,maxLines=2,overflow=TextOverflow.Ellipsis)},supportingContent={Column { Text(placeAddress(place),maxLines=3,overflow=TextOverflow.Ellipsis);if(place.source.isNotEmpty())Text(place.source,style=MaterialTheme.typography.labelSmall,color=detailInk) }},leadingContent={Icon(painterResource(R.drawable.waypoint_map_pin),null,Modifier.size(24.dp),tint=Color(0xFF9CCB83))},trailingContent={state.fix?.let{Text(formatDistance(distance(it,place.point),state.imperial),style=MaterialTheme.typography.labelSmall,color=detailInk)}},modifier=Modifier.clickable{onSelect(place)},colors=ListItemDefaults.colors(containerColor=Color.Transparent,headlineColor=nameInk,supportingColor=detailInk,trailingIconColor=detailInk))
}
