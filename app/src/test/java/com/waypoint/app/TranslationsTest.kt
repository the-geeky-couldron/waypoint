package com.waypoint.app

import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.*
import org.junit.Test
import org.w3c.dom.Element

/** A missing key silently shows English, and a changed placeholder crashes the screen that formats it. */
class TranslationsTest {
    private val resources = listOf(File("src/main/res"), File("app/src/main/res")).first { it.isDirectory }
    private val placeholder = Regex("%(?:\\d+\\$)?[ds]|%%")

    private fun texts(folder: String): Map<String, String> = buildMap {
        val parser = DocumentBuilderFactory.newInstance().newDocumentBuilder()
        File(resources, folder).listFiles { file -> file.extension == "xml" }!!.forEach { file ->
            val nodes = parser.parse(file).documentElement.childNodes
            for (i in 0 until nodes.length) {
                val node = nodes.item(i) as? Element ?: continue
                val name = node.getAttribute("name")
                when (node.tagName) {
                    "string" -> put(name, node.textContent)
                    "plurals", "string-array" -> {
                        val items = node.getElementsByTagName("item")
                        for (j in 0 until items.length) (items.item(j) as Element).let {
                            put("$name:${it.getAttribute("quantity").ifEmpty { "$j" }}", it.textContent)
                        }
                    }
                }
            }
        }
    }

    @Test fun everyTranslationIsOfferedToAndroidAndThePicker() {
        val offered = Regex("android:name=\"([^\"]+)\"").findAll(File(resources, "xml/locales_config.xml").readText())
            .map { it.groupValues[1] }.toSet()
        val translated = resources.list()!!.filter { it == "values" || File(resources, "$it/strings.xml").exists() }
            .map { texts(it).getValue("language_tag") }.toSet()
        assertEquals(offered, translated)
        val picker = File(resources, "../java/com/waypoint/app/core/LanguageSettings.kt").readText()
        for (tag in offered) assertTrue(tag, picker.contains("\"$tag\" to stringResource("))
    }

    @Test fun everyLanguageHasEveryTextWithTheSamePlaceholders() {
        val english = texts("values")
        assertTrue(english.size > 700)
        val languages = resources.list()!!.filter { it.matches(Regex("values-[a-z]{2}(-r[A-Z]{2})?")) }
        assertTrue(languages.containsAll(listOf("values-fr", "values-it", "values-pl")))
        for (language in languages) {
            val translated = texts(language)
            assertEquals("$language is missing texts", emptySet<String>(), english.keys - translated.keys)
            for ((name, text) in translated) {
                // English has no form of its own for a few or many, so those are held to its plural.
                val source = english[name.replace(Regex(":(zero|two|few|many)$"), ":other")] ?: continue
                val expected = placeholder.findAll(source).map { it.value }.sorted().toList()
                val actual = placeholder.findAll(text).map { it.value }.sorted().toList()
                // A singular may spell out or drop its number, but can only use what the plural is given.
                if (name.endsWith(":one")) {
                    val supplied = placeholder.findAll(english.getValue(name.removeSuffix("one") + "other")).map { it.value }.toSet()
                    assertTrue("$language/$name: $actual", supplied.containsAll(actual))
                } else assertEquals("$language/$name", expected, actual)
                assertFalse("$language/$name needs an escaped apostrophe", Regex("(?<!\\\\)'").containsMatchIn(text))
            }
        }
    }

    /** Polish needs a form for 2 to 4 and one for 5 and more. Without them Android falls back to "other". */
    @Test fun polishHasEveryFormItCountsWith() {
        val polish = texts("values-pl").keys
        val counted = texts("values").keys.filter { it.endsWith(":other") }.map { it.removeSuffix("other") }
        assertTrue(counted.isNotEmpty())
        assertEquals(emptyList<String>(), counted.flatMap { name -> listOf("one", "few", "many", "other").map { name + it } } - polish)
    }
}
