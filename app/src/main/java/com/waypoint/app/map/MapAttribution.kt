package com.waypoint.app

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp

@Composable fun Attribution(world:World,mode:TravelMode?=null,navigating:Boolean=false) {
    val context=LocalContext.current
    val uri=LocalUriHandler.current
    val palette=hudPalette(world)
    val profile=remember(world){WorldLegendProfiles.forWorld(world)}
    val routeColor=Color(android.graphics.Color.parseColor(
        if(world==World.SAINTS && navigating)"#86D955" else world.routeColor))
    var open by remember { mutableStateOf(false) }
    val mapDescription=stringResource(R.string.map_information)
    TextButton(onClick={open=true},modifier=Modifier.heightIn(min=48.dp).semantics{contentDescription=mapDescription}) {
        Row(Modifier.background(Ink.copy(alpha=.94f),RoundedCornerShape(4.dp)).padding(horizontal=8.dp,vertical=6.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(4.dp)){Icon(Icons.Default.Info,null,Modifier.size(14.dp),tint=Cream);Text(stringResource(R.string.map_info),color=Cream,fontSize=TypeScale.Caption)}
    }
    if(open) AlertDialog(onDismissRequest={open=false},title={Text(stringResource(R.string.map_information_world,world.title),color=palette.foreground)},text={
        Column(Modifier.heightIn(max=420.dp).verticalScroll(rememberScrollState()),verticalArrangement=Arrangement.spacedBy(8.dp)) {
            Text(stringResource(R.string.map_key),style=MaterialTheme.typography.titleSmall,color=palette.foreground)
            MapLegendRow(world,"route",profile.navigation.route,routeColor=routeColor,textColor=palette.foreground,mode=mode,navigating=navigating)
            MapLegendRow(world,"your-location",profile.navigation.position,textColor=palette.foreground)
            MapLegendRow(world,"destination",profile.navigation.destination,textColor=palette.foreground)
            Text(profile.title,style=MaterialTheme.typography.titleSmall,color=palette.foreground,modifier=Modifier.padding(top=4.dp))
            val categories=MapPoiCategories.all(context)
            Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                Column(Modifier.weight(1f)) {
                    categories.filterIndexed { index, _ -> index % 2 == 0 }.forEach { category ->
                        MapLegendRow(world,category.id,profile.aliases[category.id] ?: category.label,textColor=palette.foreground)
                    }
                }
                Column(Modifier.weight(1f)) {
                    categories.filterIndexed { index, _ -> index % 2 == 1 }.forEach { category ->
                        MapLegendRow(world,category.id,profile.aliases[category.id] ?: category.label,textColor=palette.foreground)
                    }
                }
            }
            Text(stringResource(R.string.map_data_credits),style=MaterialTheme.typography.titleSmall,color=palette.foreground,modifier=Modifier.padding(top=4.dp))
            TextButton(onClick={uri.openUri("https://www.openstreetmap.org/copyright")}){Text(stringResource(R.string.map_osm),color=palette.accent)}
            TextButton(onClick={uri.openUri("https://openfreemap.org/")}){Text(stringResource(R.string.map_tiles),color=palette.accent)}
            if(world.hasTerrain())TextButton(onClick={uri.openUri("https://github.com/tilezen/joerd/blob/master/docs/attribution.md")}){Text(stringResource(R.string.map_terrain),color=palette.accent)}
        }
    },confirmButton={TextButton(onClick={open=false}){Text(stringResource(R.string.map_close),color=palette.accent)}},
        containerColor=palette.panel,titleContentColor=palette.foreground,textContentColor=palette.foreground)
}
@Composable private fun MapLegendRow(world:World,kind:String,label:String,modifier:Modifier=Modifier,
                                     routeColor:Color=Color(android.graphics.Color.parseColor(world.routeColor)),
                                     textColor:Color=MaterialTheme.colorScheme.onSurface,
                                     mode:TravelMode?=null,navigating:Boolean=false) {
    Row(modifier.heightIn(min=30.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(7.dp)) {
        MapLegendIcon(world,kind,routeColor,mode,navigating)
        Text(label,style=MaterialTheme.typography.bodySmall,color=textColor,maxLines=1,overflow=TextOverflow.Ellipsis)
    }
}
@Composable private fun MapLegendIcon(world:World,kind:String,routeColor:Color,mode:TravelMode?,navigating:Boolean) {
    if(kind=="route") {
        Canvas(Modifier.size(26.dp)) {
            val y=size.height/2;val width=4.dp.toPx();val start=2.dp.toPx();val end=size.width-2.dp.toPx()
            val grammar=world.routeGrammar(mode,navigating)
            val pattern=world.routeLineDash(mode,navigating)
            val effect=if(grammar==RouteGrammar.SOLID) null else androidx.compose.ui.graphics.PathEffect.dashPathEffect(pattern.map{it*width*1.5f}.toFloatArray())
            drawLine(routeColor,Offset(start,y),Offset(end,y),strokeWidth=width,cap=StrokeCap.Round,pathEffect=effect)
        }
    } else {
        val context=LocalContext.current
        val night=LocalNightMapTheme.current
        val bitmap=remember(context,world,kind,night) {
            when(kind) {
                "your-location" -> mapPlayer(world)
                "destination" -> mapDestination(context,world,night)
                else -> mapPoi(context,kind,world,night)
            }.asImageBitmap()
        }
        Image(bitmap=bitmap,contentDescription=null,modifier=Modifier.size(26.dp))
    }
}
