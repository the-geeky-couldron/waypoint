package com.waypoint.app

/** An active quest with a place, shown on the browsing map. */
internal data class QuestMapPin(val id: String, val title: String, val point: Coordinate)

internal fun questMapPins(quests: List<QuestRecord>): List<QuestMapPin> = quests.mapNotNull { quest ->
    if (quest.completedAt != null) return@mapNotNull null
    val point = quest.place()?.point ?: return@mapNotNull null
    QuestMapPin(quest.id, quest.title.trim().let { if (it.length > 40) it.take(39).trimEnd() + "…" else it }, point)
}

/** One quest under the finger opens directly; several quests at the same spot open the quest list instead. */
internal fun questToOpen(ids: List<String>): String? = ids.distinct().singleOrNull()
