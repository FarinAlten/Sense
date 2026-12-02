package com.farinaltenhoener.sense.android

import android.os.Bundle
import android.app.DatePickerDialog
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.DirectionsRun
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FitnessCenter
import androidx.compose.material.icons.rounded.LocalDrink
import androidx.compose.material.icons.rounded.Mood
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.ShowChart
import androidx.compose.material.icons.rounded.Spa
import androidx.compose.material.icons.rounded.LightMode
import androidx.compose.material.icons.rounded.WaterDrop
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.lightColorScheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.DialogProperties
import java.time.LocalDate
import java.time.Period
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.roundToInt

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent { SenseApp() }
    }
}

private enum class SenseTab(val title: String, val icon: ImageVector) {
    TODAY("Heute", Icons.Rounded.LightMode),
    DATA("Daten", Icons.Rounded.ShowChart),
    TRAINING("Training", Icons.Rounded.DirectionsRun),
    DRINKING("Trinken", Icons.Rounded.WaterDrop)
}

private enum class SettingsCategory(val title: String, val icon: ImageVector) {
    PERSONAL("Persönliche Daten", Icons.Rounded.Mood),
    GENERAL("Allgemein", Icons.Rounded.Settings),
    SLEEP("Schlaf", Icons.Rounded.Bedtime),
    NOTIFICATIONS("Benachrichtigungen", Icons.Rounded.MoreHoriz),
    APPEARANCE("Darstellung", Icons.Rounded.LightMode),
    SENSE_AI("Sense AI", Icons.Rounded.Spa),
    VERSION_HISTORY("Versionsverlauf", Icons.Rounded.CalendarMonth)
}

private data class AccentChoice(val name: String, val color: Color)
private val accentChoices = listOf(
    AccentChoice("Rot", Color(0xFFD52F36)),
    AccentChoice("Blau", Color(0xFF2871D1)),
    AccentChoice("Weiß", Color(0xFFF4F4F2)),
    AccentChoice("Türkis", Color(0xFF268C87)),
    AccentChoice("Grün", Color(0xFF578449)),
    AccentChoice("Orange", Color(0xFFCE7725)),
    AccentChoice("Rosa", Color(0xFFD45A91)),
    AccentChoice("Violett", Color(0xFF8054B9))
)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SenseApp() {
    val context = LocalContext.current
    var tabName by rememberSaveable { mutableStateOf(SenseTab.TODAY.name) }
    val preferences = remember { context.getSharedPreferences("sense", 0) }
    var accentIndex by rememberSaveable { mutableIntStateOf(preferences.getInt("accent", 0).coerceIn(accentChoices.indices)) }
    var isDark by rememberSaveable { mutableStateOf(preferences.getBoolean("dark", false)) }
    var settingsOpen by rememberSaveable { mutableStateOf(false) }
    var waterDate by rememberSaveable { mutableStateOf(LocalDate.now().toString()) }
    var waterTotal by rememberSaveable { mutableIntStateOf(context.getSharedPreferences("sense", 0).getInt("water-${LocalDate.now()}", 0)) }
    var workoutDialog by remember { mutableStateOf<Workout?>(null) }
    val selectedTab = SenseTab.valueOf(tabName)
    val accent = accentChoices[accentIndex].color
    val backgroundColors = if (isDark) {
        listOf(Color(0xFF101313), Color(0xFF17191A), accent.copy(alpha = 0.12f), Color(0xFF101313))
    } else {
        listOf(accent.copy(alpha = 0.17f), Color(0xFFF2F0E7), accent.copy(alpha = 0.12f), Color(0xFFE7ECE6))
    }
    val scheme = if (isDark) darkColorScheme(primary = accent, secondary = accent, surface = Color(0xFF202322))
        else lightColorScheme(primary = accent, secondary = accent, surface = Color(0xFFFBFAF4))

    MaterialTheme(colorScheme = scheme) {
        Box(Modifier.fillMaxSize()) {
            SenseBackdrop(colors = backgroundColors)
            Scaffold(
                containerColor = Color.Transparent,
                contentWindowInsets = WindowInsets.safeDrawing,
                bottomBar = {
                    Surface(
                        modifier = Modifier.fillMaxWidth().navigationBarsPadding()
                            .padding(horizontal = 18.dp, vertical = 9.dp)
                            .border(1.dp, Color.White.copy(alpha = if (isDark) 0.2f else 0.82f), CircleShape),
                        shape = CircleShape,
                        color = (if (isDark) Color(0xFF202322) else Color(0xFFFBFAF4)).copy(alpha = 0.9f),
                        tonalElevation = 2.dp
                    ) {
                        Row(Modifier.fillMaxWidth().padding(6.dp), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                            SenseTab.entries.forEach { item ->
                                val selected = item == selectedTab
                                Column(
                                    modifier = Modifier.weight(1f).clip(CircleShape)
                                        .background(if (selected) accent.copy(alpha = if (isDark) 0.24f else 0.12f) else Color.Transparent)
                                        .clickable { tabName = item.name }.padding(vertical = 7.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.spacedBy(2.dp)
                                ) {
                                    Icon(item.icon, contentDescription = null, modifier = Modifier.size(23.dp), tint = if (selected) accent else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.84f))
                                    Text(item.title, style = MaterialTheme.typography.labelMedium, color = if (selected) accent else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.84f), maxLines = 1)
                                }
                            }
                        }
                    }
                }
            ) { insets ->
                AnimatedContent(targetState = selectedTab, label = "tab switch") { page ->
                    when (page) {
                        SenseTab.TODAY -> TodayScreen(accent, Modifier.padding(insets), onSettings = { settingsOpen = true })
                        SenseTab.DATA -> DataScreen(accent, Modifier.padding(insets), onSettings = { settingsOpen = true })
                        SenseTab.TRAINING -> TrainingScreen(accent, Modifier.padding(insets), onSettings = { settingsOpen = true }, onWorkout = { workoutDialog = it })
                        SenseTab.DRINKING -> DrinkingScreen(accent, waterTotal, waterDate, Modifier.padding(insets), onSettings = { settingsOpen = true }, onWaterDate = { waterDate = it; waterTotal = context.getSharedPreferences("sense", 0).getInt("water-$it", 0) }, onAddWater = { amount ->
                            val newTotal = waterTotal + amount
                            waterTotal = newTotal
                            context.getSharedPreferences("sense", 0).edit().putInt("water-$waterDate", newTotal).apply()
                        })
                    }
                }
            }
        }

        if (settingsOpen) {
            ModalBottomSheet(
                onDismissRequest = { settingsOpen = false },
                sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                containerColor = if (isDark) Color(0xEE202322) else Color(0xEEF9F8F1),
                tonalElevation = 0.dp
            ) {
                SettingsScreen(
                    accent = accent,
                    isDark = isDark,
                    onDarkChange = { isDark = it; preferences.edit().putBoolean("dark", it).apply() },
                    onAccentChange = { accentIndex = it; preferences.edit().putInt("accent", it).apply() },
                    onClose = { settingsOpen = false }
                )
            }
        }

        workoutDialog?.let { workout ->
            AlertDialog(
                onDismissRequest = { workoutDialog = null },
                icon = { Icon(Icons.Rounded.FitnessCenter, contentDescription = null, tint = accent) },
                title = { Text(workout.name) },
                text = { Text("${workout.date} · ${workout.duration} Min.\n\nBeispielansicht. Trainingsdaten werden später mit Health Connect verbunden.") },
                confirmButton = { TextButton(onClick = { workoutDialog = null }) { Text("Schließen") } }
            )
        }
    }
}

@Composable
private fun SenseBackdrop(colors: List<Color>) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxSize().background(Brush.linearGradient(colors, start = androidx.compose.ui.geometry.Offset(0f, 0f), end = androidx.compose.ui.geometry.Offset(constraints.maxWidth.toFloat(), constraints.maxHeight.toFloat()))))
        Box(Modifier.align(Alignment.TopStart).size(360.dp).background(Brush.radialGradient(listOf(colors.first().copy(alpha = 0.8f), Color.Transparent))))
        Box(Modifier.align(Alignment.BottomEnd).size(420.dp).background(Brush.radialGradient(listOf(colors.getOrElse(2) { colors.first() }.copy(alpha = 0.75f), Color.Transparent))))
    }
}

@Composable
private fun GlassCard(
    modifier: Modifier = Modifier,
    accent: Color,
    dark: Boolean = false,
    content: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit
) {
    val useDarkSurface = MaterialTheme.colorScheme.background.luminance() < 0.4f
    val fill = if (useDarkSurface) Color(0xFF202322).copy(alpha = 0.76f) else Color(0xFFFEFDF7).copy(alpha = 0.78f)
    Card(
        modifier = modifier.fillMaxWidth().border(1.dp, if (useDarkSurface) Color.White.copy(alpha = 0.14f) else Color.White.copy(alpha = 0.86f), RoundedCornerShape(28.dp)),
        shape = RoundedCornerShape(28.dp),
        colors = CardDefaults.cardColors(containerColor = fill),
        elevation = CardDefaults.cardElevation(defaultElevation = 0.dp)
    ) {
        Column(Modifier.padding(22.dp), content = content)
    }
}

@Composable
private fun ScreenColumn(
    modifier: Modifier = Modifier,
    title: String,
    accent: Color,
    onSettings: () -> Unit,
    content: androidx.compose.foundation.lazy.LazyListScope.() -> Unit
) {
    LazyColumn(
        modifier = modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(start = 20.dp, end = 20.dp, top = 14.dp, bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(17.dp)
    ) {
        item {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Column(Modifier.weight(1f)) {
                    Text(title, style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onBackground, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    if (title == "Guten Morgen") Text("Dein Tag in Balance", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.65f))
                }
                androidx.compose.material3.IconButton(
                    onClick = onSettings,
                    modifier = Modifier.size(52.dp).background(MaterialTheme.colorScheme.surface.copy(alpha = 0.7f), CircleShape).border(1.dp, Color.White.copy(alpha = 0.74f), CircleShape)
                ) { Icon(Icons.Rounded.Settings, contentDescription = "Einstellungen", tint = accent) }
            }
        }
        content()
    }
}

@Composable
private fun SectionTitle(title: String, detail: String? = null) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(title, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
        if (detail != null) Text(detail, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.5f))
    }
}

private data class Trend(val title: String, val icon: ImageVector, val value: String, val context: String, val move: String)
private val trendItems = listOf(
    Trend("Bewegung", Icons.Rounded.DirectionsRun, "6.240", "Schritte pro Tag", "↗ 12 % zur Vorwoche"),
    Trend("Schlaf", Icons.Rounded.Bedtime, "7 Std. 6 Min.", "Ø pro Nacht", "≈ Ähnlich wie zuvor"),
    Trend("Trinken", Icons.Rounded.WaterDrop, "1.850 ml", "Ø pro Tag", "↗ 8 % zur Vorwoche")
)

@Composable
private fun TodayScreen(accent: Color, modifier: Modifier = Modifier, onSettings: () -> Unit) {
    ScreenColumn(modifier, "Guten Morgen", accent, onSettings) {
        item {
            GlassCard(accent = accent) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.Spa, contentDescription = null, tint = accent, modifier = Modifier.size(28.dp))
                    Spacer(Modifier.width(12.dp))
                    Text("Tagesübersicht", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold)
                    Spacer(Modifier.weight(1f))
                    Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.42f))
                }
                Spacer(Modifier.height(16.dp))
                Text("Heute schon 6.240 Schritte gesammelt. Deine Werte geben dir einen Überblick über Bewegung, Schlaf und Erholung.", style = MaterialTheme.typography.bodyLarge, lineHeight = 25.sp)
            }
        }
        item { SectionTitle("Trends", "Letzte 7 Tage") }
        item { TrendsCarousel(accent) }
        item { SectionTitle("Schlaf & Erholung") }
        item {
            Column(verticalArrangement = Arrangement.spacedBy(13.dp)) {
                MetricCard(title = "Schlaf", caption = "Letzte Nacht", value = "7 Std. 6 Min.", icon = Icons.Rounded.Bedtime, accent = accent, chart = listOf(.48f, .74f, .61f, .68f, .57f, .73f, .66f, .78f))
                MetricCard(title = "Erholung", caption = "Letzte Messung · HRV", value = "52,6 ms", icon = Icons.Rounded.Favorite, accent = accent, chart = listOf(.60f, .68f, .56f, .65f, .62f, .59f, .71f, .65f))
            }
        }
        item {
            GlassCard(accent = accent) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.Bedtime, contentDescription = null, tint = accent)
                    Spacer(Modifier.width(10.dp))
                    Text("Schlafplan", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold)
                    Spacer(Modifier.weight(1f))
                    Text("7 Nächte", color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f))
                    Icon(Icons.Rounded.ChevronRight, null, tint = accent)
                }
                Spacer(Modifier.height(17.dp))
                Row(horizontalArrangement = Arrangement.SpaceBetween, modifier = Modifier.fillMaxWidth()) {
                    PlanTime("Heute ins Bett", "22:40", "☾")
                    PlanTime("Morgen aufstehen", "06:25", "☀", true)
                }
                Spacer(Modifier.height(12.dp))
                Text("7 Std. 30 Min. Schlafgelegenheit", color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f), modifier = Modifier.align(Alignment.CenterHorizontally))
            }
        }
        item {
            GlassCard(accent = accent) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.Mood, contentDescription = null, tint = accent)
                    Spacer(Modifier.width(10.dp))
                    Text("Wie fühlst du dich?", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold)
                }
                var feeling by rememberSaveable { mutableIntStateOf(2) }
                Spacer(Modifier.height(10.dp))
                Text(listOf("Erschöpft", "Müde", "Neutral", "Okay", "Sehr gut")[feeling], style = MaterialTheme.typography.bodyLarge)
                Slider(value = feeling.toFloat(), onValueChange = { feeling = it.roundToInt().coerceIn(0, 4).coerceAtMost(4) }, valueRange = 0f..4f, steps = 3, colors = SliderDefaults.colors(thumbColor = accent, activeTrackColor = accent))
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun TrendsCarousel(accent: Color) {
    val pagerState = rememberPagerState(pageCount = { trendItems.size })
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        HorizontalPager(state = pagerState, pageSpacing = 14.dp, contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 4.dp)) { page ->
            val trend = trendItems[page]
            GlassCard(accent = accent, modifier = Modifier.fillMaxWidth()) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(trend.icon, null, tint = accent, modifier = Modifier.size(27.dp))
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(trend.title, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold)
                        Text(trend.context, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.56f))
                    }
                    Text(trend.value, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Medium)
                }
                Spacer(Modifier.height(15.dp))
                Row(Modifier.fillMaxWidth().clip(CircleShape).background(accent.copy(alpha = 0.08f)).padding(horizontal = 13.dp, vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.MoreHoriz, null, tint = accent, modifier = Modifier.size(20.dp))
                    Spacer(Modifier.width(8.dp))
                    Text(trend.move, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.62f))
                }
            }
        }
        Spacer(Modifier.height(12.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            trendItems.indices.forEach { index ->
                val width by animateFloatAsState(if (pagerState.currentPage == index) 22f else 7f, label = "pager indicator")
                Box(Modifier.width(width.dp).height(7.dp).clip(CircleShape).background(if (pagerState.currentPage == index) accent else Color.Gray.copy(alpha = 0.35f)))
            }
        }
    }
}

@Composable
private fun MetricCard(title: String, caption: String, value: String, icon: ImageVector, accent: Color, chart: List<Float>) {
    GlassCard(accent = accent) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(icon, contentDescription = null, tint = accent, modifier = Modifier.size(25.dp))
            Spacer(Modifier.width(11.dp))
            Text(title, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold)
        }
        Spacer(Modifier.height(5.dp))
        Text(caption, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.52f), style = MaterialTheme.typography.bodyMedium)
        Spacer(Modifier.height(7.dp))
        Text(value, style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Normal)
        Spacer(Modifier.height(8.dp))
        Row(Modifier.fillMaxWidth().height(31.dp), horizontalArrangement = Arrangement.spacedBy(9.dp), verticalAlignment = Alignment.Bottom) {
            chart.forEach { value ->
                Box(Modifier.weight(1f).fillMaxWidth().height((9 + value * 20).dp).clip(CircleShape).background(accent.copy(alpha = 0.36f)))
            }
        }
    }
}

@Composable
private fun PlanTime(label: String, value: String, icon: String, alignRight: Boolean = false) {
    Column(horizontalAlignment = if (alignRight) Alignment.End else Alignment.Start) {
        Text("$icon  $label", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f))
        Text(value, style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Medium)
    }
}

@Composable
private fun DataScreen(accent: Color, modifier: Modifier = Modifier, onSettings: () -> Unit) {
    var range by rememberSaveable { mutableStateOf("Tag") }
    ScreenColumn(modifier, "Daten", accent, onSettings) {
        item {
            Row(Modifier.fillMaxWidth().clip(CircleShape).background(Color.White.copy(alpha = 0.45f)).padding(4.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                listOf("Tag", "Woche", "Monat").forEach { label ->
                    val selected = range == label
                    Box(Modifier.weight(1f).clip(CircleShape).background(if (selected) accent.copy(alpha = 0.16f) else Color.Transparent).clickable { range = label }.padding(vertical = 11.dp), contentAlignment = Alignment.Center) {
                        Text(label, color = if (selected) accent else MaterialTheme.colorScheme.onBackground.copy(alpha = 0.7f), fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal)
                    }
                }
            }
        }
        item { Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween, modifier = Modifier.fillMaxWidth()) { Icon(Icons.Rounded.ChevronLeft, "Vorheriger Zeitraum", Modifier.clickable { }); Column(horizontalAlignment = Alignment.CenterHorizontally) { Text("HEUTE", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.55f)); Text("28. Nov.", style = MaterialTheme.typography.titleMedium) }; Icon(Icons.Rounded.ChevronRight, "Nächster Zeitraum", Modifier.clickable { }) } }
        item { SectionTitle("Favoriten") }
        item {
            GlassCard(accent = accent) {
                DataRow("Schlaf", "7 Std. 6 Min.", Icons.Rounded.Bedtime, accent)
                DividerLine()
                DataRow("Herzfrequenzvariabilität", "52,6 ms", Icons.Rounded.Favorite, accent)
                DividerLine()
                DataRow("Schritte", "6.240", Icons.Rounded.DirectionsRun, accent)
            }
        }
        item { SectionTitle("Kategorien") }
        item {
            GlassCard(accent = accent) {
                listOf("Schlaf" to Icons.Rounded.Bedtime, "Herz" to Icons.Rounded.Favorite, "Aktivität" to Icons.Rounded.DirectionsRun, "Achtsamkeit" to Icons.Rounded.Spa).forEachIndexed { index, item ->
                    DataRow(item.first, listOf("7 Std. 6 Min.", "52,6 ms", "6.240 Schritte", "— Min.")[index], item.second, accent)
                    if (index < 3) DividerLine()
                }
            }
        }
    }
}

@Composable
private fun DataRow(title: String, value: String, icon: ImageVector, accent: Color) {
    Row(Modifier.fillMaxWidth().padding(vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, null, tint = accent, modifier = Modifier.size(24.dp))
        Spacer(Modifier.width(15.dp))
        Text(title, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge)
        Text(value, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.58f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        Icon(Icons.Rounded.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.34f))
    }
}

@Composable
private fun DividerLine() { Box(Modifier.fillMaxWidth().height(1.dp).background(Color.Gray.copy(alpha = 0.12f))) }

private data class Workout(val name: String, val date: String, val duration: Int)
private val workouts = listOf(Workout("Gehen", "Heute · 08:15", 34), Workout("Krafttraining", "Gestern · 17:20", 48), Workout("Laufen", "26. Nov. · 07:40", 29))

@Composable
private fun TrainingScreen(accent: Color, modifier: Modifier = Modifier, onSettings: () -> Unit, onWorkout: (Workout) -> Unit) {
    ScreenColumn(modifier, "Training", accent, onSettings) {
        item {
            GlassCard(accent = accent) {
                SectionTitle("Heutige Aktivität")
                Spacer(Modifier.height(15.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(progress = { .66f }, modifier = Modifier.size(112.dp), color = accent, strokeWidth = 10.dp, trackColor = accent.copy(alpha = 0.13f))
                        Column(horizontalAlignment = Alignment.CenterHorizontally) { Text("3", style = MaterialTheme.typography.headlineMedium); Text("Ringe", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.56f)) }
                    }
                    Spacer(Modifier.width(22.dp))
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        ActivityStat("Bewegung", "248 / 500 kcal", accent)
                        ActivityStat("Training", "24 / 30 Min.", Color(0xFF57A96B))
                        ActivityStat("Stehen", "8 / 12 Std.", Color(0xFF46AEBB))
                    }
                }
            }
        }
        item { SectionTitle("Trainingseinträge") }
        items(workouts) { workout ->
            GlassCard(accent = accent, modifier = Modifier.clickable { onWorkout(workout) }) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.FitnessCenter, null, tint = accent, modifier = Modifier.size(25.dp))
                    Spacer(Modifier.width(13.dp))
                    Column(Modifier.weight(1f)) { Text(workout.name, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold); Text(workout.date, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f)) }
                    Column(horizontalAlignment = Alignment.End) { Text("${workout.duration}", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Medium); Text("Min.", color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f)) }
                    Icon(Icons.Rounded.ChevronRight, null, tint = accent)
                }
            }
        }
    }
}

@Composable
private fun ActivityStat(title: String, value: String, tint: Color) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.size(9.dp).clip(CircleShape).background(tint))
        Column { Text(title, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.56f)); Text(value, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium) }
    }
}

@Composable
private fun DrinkingScreen(accent: Color, total: Int, date: String, modifier: Modifier = Modifier, onSettings: () -> Unit, onWaterDate: (String) -> Unit, onAddWater: (Int) -> Unit) {
    val day = remember(date) { runCatching { LocalDate.parse(date) }.getOrDefault(LocalDate.now()) }
    val formatter = DateTimeFormatter.ofPattern("d. MMM", Locale.GERMAN)
    ScreenColumn(modifier, "Trinken", accent, onSettings) {
        item {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                androidx.compose.material3.IconButton(onClick = { onWaterDate(day.minusDays(1).toString()) }) { Icon(Icons.Rounded.ChevronLeft, "Voriger Tag") }
                Column(horizontalAlignment = Alignment.CenterHorizontally) { Text(if (day == LocalDate.now()) "HEUTE" else day.dayOfWeek.getDisplayName(java.time.format.TextStyle.FULL, Locale.GERMAN).uppercase(Locale.GERMAN), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.55f)); Text(day.format(formatter), style = MaterialTheme.typography.titleMedium) }
                androidx.compose.material3.IconButton(onClick = { if (day.isBefore(LocalDate.now())) onWaterDate(day.plusDays(1).toString()) }) { Icon(Icons.Rounded.ChevronRight, "Nächster Tag") }
            }
        }
        item {
            GlassCard(accent = accent) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(total.toString(), style = MaterialTheme.typography.displayMedium, fontWeight = FontWeight.Light)
                    Spacer(Modifier.width(9.dp))
                    Text("ml", style = MaterialTheme.typography.titleLarge, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.56f))
                    Spacer(Modifier.weight(1f))
                    Column(horizontalAlignment = Alignment.End) { Text("TAGESZIEL", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.52f)); Text("2.000 ml", style = MaterialTheme.typography.titleMedium) }
                }
                Spacer(Modifier.height(17.dp))
                androidx.compose.material3.LinearProgressIndicator(progress = { (total / 2000f).coerceIn(0f, 1f) }, modifier = Modifier.fillMaxWidth().height(7.dp).clip(CircleShape), color = accent, trackColor = accent.copy(alpha = 0.12f))
                Spacer(Modifier.height(16.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(if (total >= 2000) "Tagesziel erreicht" else "Noch ${(2000 - total).coerceAtLeast(0)} ml", Modifier.weight(1f), color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.56f))
                    WaterButton(250, accent) { onAddWater(250) }
                    Spacer(Modifier.width(9.dp))
                    WaterButton(500, accent) { onAddWater(500) }
                }
            }
        }
        item { SectionTitle("Wasser-Einträge", "${if (total == 0) 0 else total / 250}") }
        item {
            GlassCard(accent = accent) {
                if (total == 0) Text("Noch keine Einträge", color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f), modifier = Modifier.padding(vertical = 3.dp))
                else Text("Wasser · ${total} ml", style = MaterialTheme.typography.bodyLarge)
            }
        }
        item {
            Button(onClick = { onAddWater(250) }, colors = ButtonDefaults.buttonColors(containerColor = accent.copy(alpha = 0.13f), contentColor = accent)) {
                Icon(Icons.Rounded.WaterDrop, null)
                Spacer(Modifier.width(7.dp))
                Text("+250 ml trinken")
            }
        }
    }
}

@Composable
private fun WaterButton(amount: Int, accent: Color, onClick: () -> Unit) {
    Button(onClick = onClick, colors = ButtonDefaults.buttonColors(containerColor = accent.copy(alpha = 0.13f), contentColor = accent), contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 15.dp, vertical = 8.dp)) {
        Text("+$amount", fontWeight = FontWeight.SemiBold)
    }
}

@Composable
private fun SettingsScreen(accent: Color, isDark: Boolean, onDarkChange: (Boolean) -> Unit, onAccentChange: (Int) -> Unit, onClose: () -> Unit) {
    val context = LocalContext.current
    val prefs = remember { context.getSharedPreferences("sense", 0) }
    var selectedCategory by rememberSaveable { mutableStateOf<SettingsCategory?>(null) }
    var profileName by rememberSaveable { mutableStateOf(prefs.getString("profile-name", "") ?: "") }
    var birthDate by rememberSaveable { mutableStateOf(prefs.getString("profile-birth-date", "") ?: "") }
    var gender by rememberSaveable { mutableStateOf(prefs.getString("profile-gender", "Keine Angabe") ?: "Keine Angabe") }
    var waterGoal by rememberSaveable { mutableIntStateOf(prefs.getInt("water-goal", 2000)) }
    var sleepGoal by rememberSaveable { mutableFloatStateOf(prefs.getFloat("sleep-goal", 8f)) }
    var wakeTime by rememberSaveable { mutableStateOf(prefs.getString("wake-time", "07:00") ?: "07:00") }
    var sleepPlan by rememberSaveable { mutableStateOf(prefs.getBoolean("sleep-plan", false)) }
    var bedtimeReminder by rememberSaveable { mutableStateOf(prefs.getBoolean("bedtime-reminder", true)) }
    var dailyReminder by rememberSaveable { mutableStateOf(prefs.getBoolean("daily-reminder", false)) }
    var reminderTime by rememberSaveable { mutableStateOf(prefs.getString("reminder-time", "20:00") ?: "20:00") }
    var language by rememberSaveable { mutableStateOf(prefs.getString("language", "Deutsch") ?: "Deutsch") }
    var aiEnabled by rememberSaveable { mutableStateOf(prefs.getBoolean("sense-ai-enabled", true)) }
    var choiceDialog by remember { mutableStateOf<String?>(null) }

    Column(Modifier.fillMaxWidth().fillMaxSize().padding(horizontal = 20.dp).padding(bottom = 20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 8.dp)) {
            if (selectedCategory != null) androidx.compose.material3.IconButton(onClick = { selectedCategory = null }) {
                Icon(Icons.Rounded.ChevronLeft, contentDescription = "Zurück")
            }
            Text(selectedCategory?.title ?: "Einstellungen", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
            androidx.compose.material3.IconButton(onClick = onClose) { Icon(Icons.Rounded.Close, contentDescription = "Schließen") }
        }

        if (selectedCategory == null) {
            LazyColumn(Modifier.weight(1f), contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                item {
                    SettingsGroup("Persönliche Daten", accent) {
                        SettingsCategoryRow(SettingsCategory.PERSONAL, accent) { selectedCategory = it }
                    }
                }
                item {
                    SettingsGroup("Einstellungen", accent) {
                        listOf(SettingsCategory.GENERAL, SettingsCategory.SLEEP, SettingsCategory.NOTIFICATIONS, SettingsCategory.APPEARANCE, SettingsCategory.SENSE_AI, SettingsCategory.VERSION_HISTORY).forEachIndexed { index, item ->
                            if (index > 0) androidx.compose.material3.HorizontalDivider(color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f))
                            SettingsCategoryRow(item, accent) { selectedCategory = it }
                        }
                    }
                }
            }
        } else {
            LazyColumn(Modifier.weight(1f), contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                when (selectedCategory) {
                    SettingsCategory.PERSONAL -> {
                        item {
                            SettingsGroup("Dein Profil", accent) {
                                androidx.compose.material3.OutlinedTextField(
                                    value = profileName,
                                    onValueChange = { profileName = it; prefs.edit().putString("profile-name", it).apply() },
                                    label = { Text("Name") }, singleLine = true, modifier = Modifier.fillMaxWidth()
                                )
                                Spacer(Modifier.height(8.dp))
                                SettingsActionRow("Geburtsdatum", birthDate.ifBlank { "Datum auswählen" }, accent) {
                                    val savedDate = runCatching { LocalDate.parse(birthDate) }.getOrNull() ?: LocalDate.of(2000, 1, 1)
                                    DatePickerDialog(context, { _, year, month, day ->
                                        birthDate = LocalDate.of(year, month + 1, day).toString()
                                        prefs.edit().putString("profile-birth-date", birthDate).apply()
                                    }, savedDate.year, savedDate.monthValue - 1, savedDate.dayOfMonth).show()
                                }
                                val years = runCatching { Period.between(LocalDate.parse(birthDate), LocalDate.now()).years }.getOrNull()
                                if (years != null && years >= 0) Text("Alter: " + years + " Jahre", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                                SettingsActionRow("Geschlecht", gender, accent) { choiceDialog = "Geschlecht" }
                            }
                        }
                        item {
                            SettingsGroup("Gesundheitsdaten", accent) {
                                Text("Eine Verbindung zu Gesundheitsdaten ist für Android noch nicht eingerichtet.", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.62f))
                            }
                        }
                        item {
                            SettingsGroup("Trinkziel", accent) {
                                Text("Tagesziel · " + waterGoal + " ml", style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium)
                                Slider(value = waterGoal.toFloat(), onValueChange = { waterGoal = (it.roundToInt() / 250) * 250 }, onValueChangeFinished = { prefs.edit().putInt("water-goal", waterGoal).apply() }, valueRange = 1000f..4000f, steps = 11, colors = SliderDefaults.colors(thumbColor = accent, activeTrackColor = accent))
                            }
                        }
                    }
                    SettingsCategory.GENERAL -> {
                        item { SettingsGroup("App-Sprache", accent) { SettingsActionRow("Sprache", language, accent) { choiceDialog = "App-Sprache" } } }
                        item {
                            SettingsGroup("Synchronisierung", accent) {
                                Text("Geräteübergreifende Synchronisierung ist auf Android noch nicht eingerichtet.", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.62f))
                            }
                        }
                    }
                    SettingsCategory.SLEEP -> {
                        item {
                            SettingsGroup("Schlafziel", accent) {
                                val goal = String.format(Locale.GERMANY, "%.2f", sleepGoal).trimEnd('0').trimEnd(',')
                                Text("Schlafziel · " + goal + " Stunden", style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium)
                                Slider(value = sleepGoal, onValueChange = { sleepGoal = it }, onValueChangeFinished = { prefs.edit().putFloat("sleep-goal", sleepGoal).apply() }, valueRange = 6f..10f, steps = 15, colors = SliderDefaults.colors(thumbColor = accent, activeTrackColor = accent))
                                Text("In 15-Minuten-Schritten einstellbar", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.56f))
                            }
                        }
                        item {
                            SettingsGroup("Schlafplan und Wecker", accent) {
                                SettingsSwitchRow("Schlafplan-Wecker", "Geplante Weckzeiten aktivieren", sleepPlan) { sleepPlan = it; prefs.edit().putBoolean("sleep-plan", it).apply() }
                                androidx.compose.material3.HorizontalDivider(color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f))
                                SettingsActionRow("Aufstehzeit", wakeTime, accent) {
                                    val parts = wakeTime.split(":").mapNotNull { it.toIntOrNull() }
                                    android.app.TimePickerDialog(context, { _, hour, minute ->
                                        wakeTime = "%02d:%02d".format(hour, minute)
                                        prefs.edit().putString("wake-time", wakeTime).apply()
                                    }, parts.getOrElse(0) { 7 }, parts.getOrElse(1) { 0 }, true).show()
                                }
                                androidx.compose.material3.HorizontalDivider(color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f))
                                SettingsSwitchRow("30-Minuten-Erinnerung", "Vor der empfohlenen Bettzeit", bedtimeReminder) { bedtimeReminder = it; prefs.edit().putBoolean("bedtime-reminder", it).apply() }
                            }
                        }
                    }
                    SettingsCategory.NOTIFICATIONS -> item {
                        SettingsGroup("Check-in", accent) {
                            SettingsSwitchRow("Tägliche Erinnerung", "Erinnert dich an deinen Check-in", dailyReminder) { dailyReminder = it; prefs.edit().putBoolean("daily-reminder", it).apply() }
                            if (dailyReminder) {
                                androidx.compose.material3.HorizontalDivider(color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f))
                                SettingsActionRow("Uhrzeit", reminderTime, accent) {
                                    val parts = reminderTime.split(":").mapNotNull { it.toIntOrNull() }
                                    android.app.TimePickerDialog(context, { _, hour, minute ->
                                        reminderTime = "%02d:%02d".format(hour, minute)
                                        prefs.edit().putString("reminder-time", reminderTime).apply()
                                    }, parts.getOrElse(0) { 20 }, parts.getOrElse(1) { 0 }, true).show()
                                }
                            }
                        }
                    }
                    SettingsCategory.APPEARANCE -> {
                        item {
                            SettingsGroup("Erscheinungsbild", accent) {
                                Text("Akzentfarbe", style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium)
                                Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                    accentChoices.forEachIndexed { index, choice ->
                                        Box(Modifier.size(40.dp).clip(CircleShape).background(choice.color).border(if (choice.color == accent) 3.dp else 1.dp, if (choice.name == "Weiß") Color.Gray.copy(alpha = 0.5f) else Color.White, CircleShape).clickable { onAccentChange(index) }, contentAlignment = Alignment.Center) {
                                            if (choice.color == accent) Icon(Icons.Rounded.Check, null, tint = if (choice.name == "Weiß") Color.DarkGray else Color.White, modifier = Modifier.size(20.dp))
                                        }
                                    }
                                }
                                SettingsSwitchRow("Dunkle Darstellung", "Dunkles Farbschema verwenden", isDark, onDarkChange)
                            }
                        }
                        item {
                            SettingsGroup("App-Icon", accent) {
                                Text("Sense · Rot", style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium)
                                Text("Weitere App-Symbole werden später ergänzt.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.56f))
                            }
                        }
                    }
                    SettingsCategory.SENSE_AI -> item {
                        SettingsGroup("Persönliche Unterstützung", accent) {
                            SettingsSwitchRow("Sense AI", "Tagesübersicht und Gesundheitschat", aiEnabled) { aiEnabled = it; prefs.edit().putBoolean("sense-ai-enabled", it).apply() }
                        }
                    }
                    SettingsCategory.VERSION_HISTORY -> item {
                        SettingsGroup("Versionsverlauf", accent) {
                            Text("Version 1.0", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                            Spacer(Modifier.height(8.dp))
                            Text("Gesundheitsübersicht, Trends, Schlafplan und Trinkprotokoll.", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f))
                        }
                    }
                    null -> Unit
                }
            }
        }
    }

    when (choiceDialog) {
        "Geschlecht" -> SettingsChoiceDialog("Geschlecht", listOf("Weiblich", "Männlich", "Divers", "Keine Angabe"), gender, { value ->
            gender = value
            prefs.edit().putString("profile-gender", value).apply()
            choiceDialog = null
        }, { choiceDialog = null })
        "App-Sprache" -> SettingsChoiceDialog("App-Sprache", listOf("Gerätesprache", "Deutsch", "English", "Español", "Français"), language, { value ->
            language = value
            prefs.edit().putString("language", value).apply()
            choiceDialog = null
        }, { choiceDialog = null })
    }
}

@Composable
private fun SettingsGroup(title: String, accent: Color, content: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.62f), modifier = Modifier.padding(start = 4.dp))
        Surface(
            modifier = Modifier.fillMaxWidth().border(1.dp, Color.White.copy(alpha = 0.68f), RoundedCornerShape(24.dp)),
            shape = RoundedCornerShape(24.dp), color = MaterialTheme.colorScheme.surface.copy(alpha = 0.87f), tonalElevation = 1.dp
        ) {
            Column(Modifier.padding(horizontal = 18.dp, vertical = 12.dp), content = content)
        }
    }
}

@Composable
private fun SettingsCategoryRow(category: SettingsCategory, accent: Color, onClick: (SettingsCategory) -> Unit) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).clickable { onClick(category) }.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(category.icon, null, tint = accent, modifier = Modifier.size(22.dp))
        Spacer(Modifier.width(13.dp))
        Text(category.title, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        Icon(Icons.Rounded.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.42f))
    }
}

@Composable
private fun SettingsActionRow(title: String, value: String, accent: Color, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable { onClick() }.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        Text(value, style = MaterialTheme.typography.bodyMedium, color = accent)
        Icon(Icons.Rounded.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.42f))
    }
}

@Composable
private fun SettingsSwitchRow(title: String, detail: String, checked: Boolean, onCheckedChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable { onCheckedChange(!checked) }.padding(vertical = 5.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f).padding(end = 14.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(title, style = MaterialTheme.typography.bodyLarge)
            Text(detail, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.58f))
        }
        androidx.compose.material3.Switch(checked = checked, onCheckedChange = onCheckedChange)
    }
}

@Composable
private fun SettingsChoiceDialog(title: String, options: List<String>, selected: String, onSelect: (String) -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column {
                options.forEach { option ->
                    TextButton(onClick = { onSelect(option) }, modifier = Modifier.fillMaxWidth()) {
                        Text(if (option == selected) "✓  " + option else option, modifier = Modifier.fillMaxWidth())
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("Schließen") } }
    )
}
