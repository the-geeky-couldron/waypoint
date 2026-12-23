"""Stage the map layers that Android's WorldMap adds at runtime, for the native iOS map."""

# id, category group, minimum zoom, initial rank, (zoom, rank) steps, icon scale. Drawn in this order.
# test_ios_cartography.py compares these with WorldMap.kt.
LAYERS = [
    ("other", None, 18.6, None, [], .8),
    ("discovery", "discovery", 14.2, 4, [(15.5, 10), (16.8, 24), (17.8, 45), (18.6, 999)], .9),
    ("utility", "utility", 14, 10, [(15.5, 35), (17.5, 120), (18.6, 999)], .9),
    ("community", "community", 14.8, 3, [(16, 8), (17.5, 25), (18.6, 999)], .9),
    ("support", "support", 17.8, 20, [(18.6, 999)], .8),
    ("social", "social", 14.8, 80, [(17.5, 160), (18.6, 999)], 1),
    ("essential", "essential", 13.2, 2, [(14.5, 12), (16, 36), (17.5, 100), (18.6, 999)], 1),
]
ICON_STOPS = [(12, 1.15), (14, 1.15), (16, 1.3), (18, 1.6), (20, 1.95), (22, 2.2)]
LABEL_STOPS = [(12, 11), (16, 12), (18, 14), (20, 16)]


def interpolate(stops):
    return ["interpolate", ["linear"], ["zoom"]] + [value for stop in stops for value in stop]


def matches(category):
    clauses = [["in", ["get", key], ["literal", category[field]]]
               for key, field in (("class", "classes"), ("subclass", "subclasses")) if category[field]]
    return clauses[0] if len(clauses) == 1 else ["any", *clauses]


def discovery_layers(categories, font, poi_scale, light_labels):
    icon = ["case"]
    for category in categories[1:]:
        icon += [matches(category), "poi-" + category["id"]]
    icon.append("poi-" + categories[0]["id"])
    listed = [category for category in categories if category["classes"]]
    scale = max(poi_scale, 1.1) * 1.2
    layers = []
    for name, group, minimum, initial, steps, size in LAYERS:
        if group is None:
            predicate = ["!", ["any", *(matches(category) for category in listed)]]
        else:
            members = [matches(category) for category in listed if category["group"] == group]
            if not members: raise ValueError("No map icons in group " + group)
            rank = ["step", ["zoom"], initial] + [value for step in steps for value in step]
            predicate = ["all", ["any", *members], ["<=", ["coalesce", ["get", "rank"], 0], rank]]
        layers.append({
            "id": f"waypoint-{name}-places", "type": "symbol", "source": "openmaptiles", "source-layer": "poi",
            "minzoom": minimum, "filter": predicate,
            "layout": {
                "icon-image": icon, "icon-size": interpolate((zoom, round(value * scale * size, 4)) for zoom, value in ICON_STOPS),
                "icon-allow-overlap": False, "icon-padding": 5, "text-font": font,
                "text-field": ["step", ["zoom"], "", 17.2, ["coalesce", ["get", "name:en"], ["get", "name_en"], ["get", "name"], ""]],
                "text-size": interpolate(LABEL_STOPS), "text-optional": True, "text-offset": [0, 2]},
            "paint": {"text-color": "#EEEEDF" if light_labels else "#282E26",
                      "text-halo-color": "#18201C" if light_labels else "#E3DABF", "text-halo-width": 1.5},
        })
    return layers


def raise_buildings(layers):
    """3D buildings go above roads and below street names, as Android's raiseBuildingExtrusionsAboveRoads does."""
    raised = [layer for layer in layers if layer["type"] == "fill-extrusion"]
    if not raised or not any(layer["id"] == "waypoint-road-labels" for layer in layers): return layers
    rest = [layer for layer in layers if layer["type"] != "fill-extrusion"]
    index = next(index for index, layer in enumerate(rest) if layer["id"] == "waypoint-road-labels")
    return rest[:index] + raised + rest[index:]


def map_font(style):
    return next(layer["layout"]["text-font"] for layer in style["layers"] if "text-font" in layer.get("layout", {}))


def prepare_style(style, world, categories):
    art = world["mapArt"]
    return {**style, "layers": raise_buildings(style["layers"])
            + discovery_layers(categories, map_font(style), art["poiScale"], art["lightLabels"])}
