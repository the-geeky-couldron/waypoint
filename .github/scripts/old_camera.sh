#!/usr/bin/env bash
# Temporary: the released 3.0.3 camera, with the name the new tests call.
set -euo pipefail
M=app/src/main/java/com/waypoint/app/map
cp .github/scripts/old/WorldMap.kt.txt $M/WorldMap.kt; cp .github/scripts/old/MapCameraPolicy.kt.txt $M/MapCameraPolicy.kt
echo 'internal fun NavState.arrivedAtDestination(): NavState = copy(navigating=false,arrived=true,offRoute=false,routing=false)' >> $M/MapCameraPolicy.kt
