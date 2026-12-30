package com.waypoint.app

internal data class BundledReleaseNotes(val versionCode: Int, val asset: String)

/** Published Android releases, oldest first. Bundling notes keeps skipped versions available offline. */
internal val publishedReleaseNotes = listOf(
    BundledReleaseNotes(2_001, "release-notes-0.2.1.md"),
    BundledReleaseNotes(2_003, "release-notes-0.2.3.md"),
    BundledReleaseNotes(1_000_000, "release-notes-1.0.0.md"),
    BundledReleaseNotes(1_001_000, "release-notes-1.1.0.md"),
    BundledReleaseNotes(1_005_000, "release-notes-1.5.0.md"),
    BundledReleaseNotes(2_000_000, "release-notes-2.0.0.md"),
    BundledReleaseNotes(2_000_001, "release-notes-2.0.1.md"),
    BundledReleaseNotes(2_005_000, "release-notes-2.5.0.md"),
    BundledReleaseNotes(2_005_001, "release-notes-2.5.1.md"),
    BundledReleaseNotes(2_005_002, "release-notes-2.5.2.md"),
    BundledReleaseNotes(2_005_003, "release-notes-2.5.3.md"),
    BundledReleaseNotes(2_005_004, "release-notes-2.5.4.md"),
    BundledReleaseNotes(2_006_000, "release-notes-2.6.0.md"),
    BundledReleaseNotes(2_006_005, "release-notes-2.6.5.md"),
    BundledReleaseNotes(2_006_006, "release-notes-2.6.6.md"),
    BundledReleaseNotes(2_007_000, "release-notes-2.7.0.md"),
    BundledReleaseNotes(2_007_005, "release-notes-2.7.5.md"),
    BundledReleaseNotes(2_008_000, "release-notes-2.8.0.md"),
    BundledReleaseNotes(2_008_001, "release-notes-2.8.1.md"),
    BundledReleaseNotes(2_008_002, "release-notes-2.8.2.md"),
    BundledReleaseNotes(2_008_003, "release-notes-2.8.3.md"),
    BundledReleaseNotes(2_009_000, "release-notes-2.9.0.md"),
    BundledReleaseNotes(3_000_000, "release-notes-3.0.0.md"),
    BundledReleaseNotes(3_000_001, "release-notes-3.0.1.md"),
    BundledReleaseNotes(3_000_002, "release-notes-3.0.2.md"),
    BundledReleaseNotes(3_000_003, "release-notes-3.0.3.md"),
)

internal fun releaseNotesAfter(lastSeenCode: Int, installedCode: Int): List<BundledReleaseNotes> =
    publishedReleaseNotes.filter { it.versionCode > lastSeenCode && it.versionCode <= installedCode }
