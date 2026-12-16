package com.roavvy.prod

/**
 * Maps image-classifier labels to the Roavvy label vocabulary (M89, ADR-134).
 *
 * Android port of ios/Runner/LabelNormalizer.swift. On iOS the input is Apple
 * Vision `VNClassifyImageRequest` identifiers (lower_snake_case); on Android it
 * is the Google ML Kit base image-labeling model (Title Case, e.g.
 * "Fast food"). Labels are keyed as lower_snake_case so both vocabularies
 * share one table: the Apple identifiers are kept verbatim and the ML Kit
 * labels are added alongside.
 *
 * Raw ML labels never cross the MethodChannel — only normalised Roavvy values.
 * Unknown labels are discarded.
 */
object LabelNormalizer {

    /** One classifier observation: raw label text and confidence 0..1. */
    data class Observation(val label: String, val confidence: Float)

    /**
     * Normalises [observations] into a structured Roavvy label map with any of
     * the keys primaryScene, secondaryScene, activity, mood, subjects, plus
     * labelConfidence (always present). Same shape as the Swift version.
     */
    fun normalise(observations: List<Observation>, threshold: Float = 0.35f): Map<String, Any> {
        val qualifying = observations
            .filter { it.confidence >= threshold }
            .sortedByDescending { it.confidence }

        var primaryScene: String? = null
        var secondaryScene: String? = null
        val activity = mutableListOf<String>()
        val mood = mutableListOf<String>()
        val subjects = mutableListOf<String>()
        var maxConfidence = 0f

        for (obs in qualifying) {
            val id = key(obs.label)
            maxConfidence = maxOf(maxConfidence, obs.confidence)

            val scene = SCENE[id]
            if (scene != null) {
                if (primaryScene == null) {
                    primaryScene = scene
                } else if (secondaryScene == null && scene != primaryScene) {
                    secondaryScene = scene
                }
                continue
            }
            val m = MOOD[id]
            if (m != null && m !in mood) { mood += m; continue }
            val a = ACTIVITY[id]
            if (a != null && a !in activity) { activity += a; continue }
            val s = SUBJECT[id]
            if (s != null && s !in subjects) { subjects += s; continue }
            // Unknown label — discard.
        }

        val result = linkedMapOf<String, Any>()
        primaryScene?.let { result["primaryScene"] = it }
        secondaryScene?.let { result["secondaryScene"] = it }
        if (activity.isNotEmpty()) result["activity"] = activity
        if (mood.isNotEmpty()) result["mood"] = mood
        if (subjects.isNotEmpty()) result["subjects"] = subjects
        result["labelConfidence"] = maxConfidence.toDouble()
        return result
    }

    /** "Fast food" -> "fast_food"; Apple identifiers pass through unchanged. */
    private fun key(label: String): String =
        label.trim().lowercase().replace(Regex("[\\s-]+"), "_")

    // ── Scene ────────────────────────────────────────────────────────────────

    private val SCENE: Map<String, String> = mapOf(
        // beach — Apple
        "seashore" to "beach", "beach" to "beach", "coast" to "beach", "shore" to "beach",
        // beach — ML Kit
        "sand" to "beach", "surfing" to "beach", "surfboard" to "beach", "reef" to "beach",
        "snorkeling" to "beach", "scuba_diving" to "beach", "windsurfing" to "beach",
        // lake — Apple
        "lakeside" to "lake", "lake" to "lake", "pond" to "lake", "reservoir" to "lake",
        // lake — ML Kit
        "river" to "lake", "waterfall" to "lake", "swamp" to "lake",
        // city — Apple
        "cityscape" to "city", "street" to "city", "downtown" to "city", "town" to "city",
        // city — ML Kit
        "skyscraper" to "city", "skyline" to "city",
        // mountain — Apple
        "mountain" to "mountain", "alp" to "mountain", "peak" to "mountain", "cliff" to "mountain",
        "mountainous_landforms" to "mountain",
        // mountain — ML Kit
        "volcano" to "mountain", "canyon" to "mountain", "cave" to "mountain",
        // island
        "island" to "island",
        // desert — Apple + ML Kit
        "desert" to "desert", "sand_dune" to "desert", "sandstone" to "desert", "dune" to "desert",
        // forest — Apple + ML Kit
        "forest" to "forest", "jungle" to "forest", "woodland" to "forest",
        "rainforest" to "forest", "tree" to "forest",
        // snow — Apple + ML Kit
        "snowfield" to "snow", "glacier" to "snow", "ski_slope" to "snow", "snow" to "snow",
        "ice" to "snow", "iceberg" to "snow", "icicle" to "snow",
        // countryside — Apple + ML Kit
        "countryside" to "countryside", "farmland" to "countryside", "pasture" to "countryside",
        "field" to "countryside", "meadow" to "countryside", "farm" to "countryside",
        "prairie" to "countryside", "ranch" to "countryside", "barn" to "countryside",
        // coast (rocky, distinct from beach) — Apple + ML Kit
        "coastal_and_oceanic_landforms" to "coast", "headland" to "coast", "cape" to "coast",
        "pier" to "coast", "lighthouse" to "coast",
    )

    // ── Mood ─────────────────────────────────────────────────────────────────

    private val MOOD: Map<String, String> = mapOf(
        "sunset" to "sunset", "dusk" to "sunset",
        "sunrise" to "sunrise", "dawn" to "sunrise",
        "golden_hour" to "golden_hour",
        "night" to "night", "nighttime" to "night", "astronomical_object" to "night",
        // ML Kit
        "aurora" to "night", "moon" to "night", "star" to "night", "fireworks" to "night",
        "nebula" to "night", "comet" to "night",
    )

    // ── Activity ─────────────────────────────────────────────────────────────

    private val ACTIVITY: Map<String, String> = mapOf(
        "hiking" to "hiking", "trekking" to "hiking", "backpacking" to "hiking",
        "camping" to "hiking",
        "skiing" to "skiing", "snowboarding" to "skiing",
        "boat" to "boat", "ship" to "boat", "yacht" to "boat", "sailboat" to "boat",
        "watercraft" to "boat",
        "kayak" to "boat", "canoe" to "boat", "rafting" to "boat", "speedboat" to "boat",
        "skiff" to "boat", "frigate" to "boat", "brig" to "boat",
        "road" to "roadtrip", "highway" to "roadtrip", "asphalt" to "roadtrip",
        "car" to "roadtrip", "van" to "roadtrip",
        "food" to "food", "meal" to "food", "restaurant" to "food", "dish" to "food",
        "cuisine" to "food", "lunch" to "food", "supper" to "food", "eating" to "food",
        "pizza" to "food", "sushi" to "food", "bento" to "food", "cheeseburger" to "food",
        "fast_food" to "food", "hot_dog" to "food", "pho" to "food", "couscous" to "food",
        "pasteles" to "food", "gelato" to "food", "bread" to "food", "cake" to "food",
        "cookie" to "food", "pie" to "food", "vegetable" to "food", "fruit" to "food",
        "menu" to "food", "tableware" to "food", "cutlery" to "food",
    )

    // ── Subject ──────────────────────────────────────────────────────────────

    private val SUBJECT: Map<String, String> = mapOf(
        "person" to "people", "people" to "people", "crowd" to "people", "smile" to "people",
        "group" to "group", "party" to "group", "team" to "group", "carnival" to "group",
        "selfie" to "selfie", "portrait" to "selfie",
        "landmark" to "landmark", "monument" to "landmark",
        "statue" to "landmark", "ruins" to "landmark", "castle" to "landmark",
        "palace" to "landmark", "tower" to "landmark", "bridge" to "landmark",
        "ferris_wheel" to "landmark",
        "architecture" to "architecture", "building" to "architecture",
        "church" to "architecture", "cathedral" to "architecture", "temple" to "architecture",
        "mosque" to "architecture", "museum" to "architecture",
    )
}
