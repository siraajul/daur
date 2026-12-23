import ActivityKit
import SwiftUI
import WidgetKit

// Daur widgets (design: design/widgets.html). The Flutter app writes the values into the App Group
// (lib/widget_sync.dart); everything visual is drawn here, to the same design as the Android ones (WidgetFace.kt).

private let appGroup = "group.com.siraj.daur"

// lib/theme.dart's tokens, by day and by night
private func shade(_ light: UInt32, _ dark: UInt32) -> Color {
  func c(_ v: UInt32) -> UIColor {
    UIColor(red: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
  }
  return Color(UIColor { $0.userInterfaceStyle == .dark ? c(dark) : c(light) })
}
private let card = shade(0xFFFFFF, 0x19201C)
private let ink = shade(0x16211B, 0xEDF3EF)
private let ink2 = shade(0x5B6861, 0xA0ADA5)
private let faint = shade(0xE3E9E4, 0x2B352F)
private let accent = shade(0x1B7A4B, 0x5ED199)
private let onAccent = shade(0xFFFFFF, 0x05281A)
private let soft = shade(0xE2F2E8, 0x1D3A2B)
private let clay = shade(0xB4472E, 0xF09B82)

private func x(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font { .system(size: size, weight: weight) }

// MARK: - Data written by the app

struct Day {
  let lap, meters, kcalPct, water, steps, target, mealNum, waterGoal, streak: Int
  let date, waterGoalText, nextName, nextWhen, kcalText, kcalBig, kcalLabel, walkSub, mealTitle, mealSub, mealWhen, mealBtn, mealCap, dau: String
  let words: [String: String] // the app's own words in its language (lib/widget_sync.dart, "w_…")
  let finish, mealDone, hasSteps, burnOver: Bool
  let legs: [(name: String, sub: String, state: String)]

  static func read() -> Day {
    let d = UserDefaults(suiteName: appGroup)
    func s(_ k: String, _ def: String = "") -> String { d?.string(forKey: k) ?? def }
    func i(_ k: String, _ def: Int = 0) -> Int { d?.object(forKey: k) == nil ? def : d!.integer(forKey: k) }
    return Day(
      lap: i("lap_n", 1), meters: i("meters"), kcalPct: i("kcal_pct"), water: i("water_glasses"),
      steps: i("walk_steps"), target: max(1000, i("walk_target", 7000)), mealNum: i("meal_num", 100),
      waterGoal: max(1, i("water_goal", 14)), streak: i("streak"),
      date: s("date"), waterGoalText: s("water_goal_text", "of 3.5 L"), nextName: s("next_name", "Open Daur"), nextWhen: s("next_when"), kcalText: s("kcal_text"),
      kcalBig: s("kcal_big", "–"), kcalLabel: s("kcal_label", "kcal left"),
      walkSub: s("walk_sub", "steps"), mealTitle: s("meal_title", "Open Daur"), mealSub: s("meal_sub"),
      mealWhen: s("meal_when"), mealBtn: s("meal_btn", "Log"), mealCap: s("meal_cap"), dau: s("dau", "waiting"),
      words: Dictionary(uniqueKeysWithValues: ["day", "streak", "meals", "next", "water", "litre", "full", "glass", "steps"].compactMap { k in
        d?.string(forKey: "w_\(k)").map { (k, $0) }
      }),
      finish: i("finish") == 1, mealDone: i("meal_done") == 1, hasSteps: d?.object(forKey: "walk_steps") != nil,
      burnOver: i("burn_over") == 1,
      legs: (1...4).map { (s("leg\($0)_name"), s("leg\($0)_sub"), s("leg\($0)_state", "todo")) })
  }

  static let sample = Day(
    lap: 23, meters: 200, kcalPct: 56, water: 7, steps: 5410, target: 8000, mealNum: 300,
    waterGoal: 14, streak: 6,
    date: "Thu 9 Oct", waterGoalText: "of 3.5 L", nextName: "Snack", nextWhen: "16:30–18:00", kcalText: "1,002 / 1,800 kcal",
    kcalBig: "798", kcalLabel: "kcal left",
    walkSub: "2,590 to go", mealTitle: "Snack", mealSub: "Banana and whey · 212 kcal",
    mealWhen: "16:30–18:00", mealBtn: "Log", mealCap: "Tomorrow · 08:00", dau: "waiting", words: [:], finish: false, mealDone: false, hasSteps: true,
    burnOver: false,
    legs: [("Breakfast", "8:41 · 384 kcal", "done"), ("Lunch", "13:52 · 618 kcal", "done"),
           ("Snack", "16:30–18:00", "next"), ("Dinner", "20:00–21:00", "todo")])

  var meals: Int { meters / 100 }
  func word(_ k: String, _ english: String) -> String { words[k] ?? english }
  var dayName: String { word("day", "Day \(lap)") }
  var mealsLine: String { word("meals", finish ? "84 days done" : "\(meals) of 4 meals") }
  var streakLine: String { word("streak", streak > 1 ? "\(streak)-day streak" : "") }
  var dayLine: String { streakLine.isEmpty ? dayName : "\(dayName) · \(streakLine)" }
}

struct DayEntry: TimelineEntry {
  let date: Date
  let day: Day
}

struct DayProvider: TimelineProvider {
  func placeholder(in context: Context) -> DayEntry { DayEntry(date: Date(), day: .sample) }
  func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
    completion(DayEntry(date: Date(), day: context.isPreview ? .sample : .read()))
  }
  // The app pushes updates on every change; an hourly refresh is only a fallback (a new day, a new lap).
  func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
    completion(Timeline(entries: [DayEntry(date: Date(), day: .read())], policy: .after(Date().addingTimeInterval(3600))))
  }
}

// MARK: - Parts: the app's ring, the four steps, a filling water line

/// A ring from the top round to [frac], or a dial open at the bottom with [gap].
struct RingView: View {
  let frac: Double
  var width: CGFloat = 11
  var color: Color = accent
  var gap = false
  var body: some View {
    let whole = gap ? 0.75 : 1.0
    let style = StrokeStyle(lineWidth: width, lineCap: .round)
    ZStack {
      Circle().trim(from: 0, to: whole).stroke(faint, style: style)
      if frac > 0.004 {
        Circle().trim(from: 0, to: whole * min(1, frac)).stroke(color, style: style).widgetAccentable()
      }
    }
    .rotationEffect(.degrees(gap ? 135 : -90))
    .padding(width / 2)
  }
}

/// The calorie ring with what's left (or to burn) in it.
struct CalorieRing: View {
  let day: Day
  var body: some View {
    GeometryReader { g in
      let size = min(g.size.width, g.size.height)
      ZStack {
        RingView(frac: day.burnOver ? 1 : Double(day.kcalPct) / 100, width: size * 0.095, color: day.burnOver ? clay : accent)
        VStack(spacing: 0) {
          Text(day.kcalBig).font(x(size * 0.235)).monospacedDigit().foregroundStyle(day.burnOver ? clay : ink)
          Text(day.kcalLabel).font(x(min(14, max(10, size * 0.1)), .medium)).foregroundStyle(ink2)
        }
        .lineLimit(1).minimumScaleFactor(0.6).frame(width: size * 0.68)
      }
      .frame(width: size, height: size).position(x: g.size.width / 2, y: g.size.height / 2)
    }
    .aspectRatio(1, contentMode: .fit)
  }
}

/// The day's four meals as steps: done green, the rest faint.
struct MealSteps: View {
  let day: Day
  var body: some View {
    HStack(spacing: 4) {
      ForEach(0..<4) { i in Capsule().fill(day.legs[i].state == "done" ? accent : faint).frame(height: 7) }
    }
    .widgetAccentable()
  }
}

/// Dau (tool/widget_birds.dart draws him from the app's own), turned to face the words: waiting,
/// pleased, or asleep at night. Never cross.
struct Bird: View {
  let day: Day
  let at: Date
  let size: CGFloat
  private var pose: String {
    let h = Calendar.current.component(.hour, from: at)
    return h >= 22 || h < 6 ? "dau_tired" : day.dau == "cheer" ? "dau_cheer" : "dau_waiting"
  }
  @ViewBuilder private var art: some View {
    // in his own colours on a tinted home screen too
    if #available(iOS 18.0, *) {
      Image(pose).resizable().widgetAccentedRenderingMode(.fullColor)
    } else {
      Image(pose).resizable()
    }
  }
  var body: some View {
    art.frame(width: size, height: size).scaleEffect(x: -1).accessibilityHidden(true)
  }
}

/// The water in the card: a slow wave, higher with every glass.
struct WaterLine: Shape {
  let frac: Double
  func path(in r: CGRect) -> Path {
    var p = Path()
    guard frac > 0 else { return p }
    let top = r.maxY - r.height * 0.92 * min(1, frac), a: CGFloat = frac >= 1 ? 0 : 6.4, w = r.width
    p.move(to: CGPoint(x: r.minX, y: top))
    p.addCurve(to: CGPoint(x: r.minX + w * 0.5, y: top), control1: CGPoint(x: r.minX + w * 0.18, y: top - a), control2: CGPoint(x: r.minX + w * 0.32, y: top - a))
    p.addCurve(to: CGPoint(x: r.maxX, y: top), control1: CGPoint(x: r.minX + w * 0.68, y: top + a), control2: CGPoint(x: r.minX + w * 0.82, y: top + a))
    p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
    p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
    p.closeSubpath()
    return p
  }
}

// MARK: - Today

struct TodayView: View {
  @Environment(\.widgetFamily) var family
  let day: Day
  let at: Date

  var body: some View {
    switch family {
    case .accessoryCircular:
      Gauge(value: Double(day.meals), in: 0...4) { Image(systemName: "fork.knife") } currentValueLabel: { Text("\(day.meals)/4").font(x(14)) }
        .gaugeStyle(.accessoryCircularCapacity)
    case .accessoryRectangular:
      VStack(alignment: .leading, spacing: 1) {
        Text("\(day.kcalBig) \(day.kcalLabel)").font(x(15, .bold)).widgetAccentable()
        Text("\(day.nextName) \(day.nextWhen)").font(.system(size: 13, weight: .semibold)).lineLimit(1)
        Text(day.mealsLine).font(.system(size: 12)).opacity(0.75)
      }
    case .systemSmall:
      VStack(spacing: 10) {
        CalorieRing(day: day)
        MealSteps(day: day)
      }
    case .systemLarge:
      VStack(spacing: 14) {
        HStack(spacing: 18) {
          CalorieRing(day: day).frame(maxWidth: 146)
          VStack(alignment: .leading, spacing: 3) {
            Bird(day: day, at: at, size: 48).padding(.bottom, -4)
            Text(day.date).font(x(13, .medium)).foregroundStyle(ink2)
            Text(day.mealsLine).font(x(21)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
            MealSteps(day: day).padding(.vertical, 7)
            Text(day.dayLine).font(x(13, .medium)).foregroundStyle(ink2).lineLimit(1).minimumScaleFactor(0.8)
          }
        }
        VStack(spacing: 0) { ForEach(0..<4) { i in meal(i) } }
      }
    default:
      HStack(spacing: 18) {
        CalorieRing(day: day)
        VStack(alignment: .leading, spacing: 2) {
          HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
              Text(day.dayName).font(x(14, .bold)).foregroundStyle(ink)
              Text(day.streakLine).font(x(12, .medium)).foregroundStyle(ink2)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Bird(day: day, at: at, size: 56).padding(.top, -6)
          }
          Spacer(minLength: 0)
          Text(day.nextName).font(x(20)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
          Text(day.nextWhen).font(x(13, .medium)).foregroundStyle(ink2)
          MealSteps(day: day).padding(.top, 8)
        }
      }
    }
  }

  private func meal(_ i: Int) -> some View {
    let l = day.legs[i]
    return HStack(spacing: 12) {
      Group {
        if l.state == "done" {
          Circle().fill(accent).overlay { Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(onAccent) }
        } else {
          Circle().strokeBorder(l.state == "next" ? accent : faint, lineWidth: 2.4)
        }
      }
      .frame(width: 22, height: 22).widgetAccentable()
      Text(l.name).font(x(15, .bold)).foregroundStyle(l.state == "skip" ? ink2 : ink).lineLimit(1)
      Spacer(minLength: 8)
      Text(l.sub).font(x(13, .medium)).monospacedDigit().foregroundStyle(ink2).lineLimit(1)
    }
    .frame(maxHeight: .infinity)
  }
}

struct DaurWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "DaurWidget", provider: DayProvider()) { e in
      TodayView(day: e.day, at: e.date).containerBackground(card, for: .widget).widgetURL(URL(string: "daur://open?homeWidget"))
    }
    .configurationDisplayName("Daur · Today")
    .description("Calories left and your next meal. Large shows all four meals.")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular])
  }
}

// MARK: - Water, Next meal, Walk

struct WaterView: View {
  let day: Day
  var body: some View {
    let g = day.water, full = g >= day.waterGoal
    VStack(alignment: .leading, spacing: 1) {
      Text(day.word("water", "Water")).font(x(14, .bold)).foregroundStyle(ink)
      HStack(alignment: .firstTextBaseline, spacing: 3) {
        Text(g % 4 == 0 ? "\(g / 4)" : String(format: "%g", Double(g) / 4)).font(x(36)).monospacedDigit()
        Text(day.word("litre", "L")).font(x(17, .bold))
      }
      .foregroundStyle(ink)
      Text(full ? day.word("full", "Done for today") : day.waterGoalText).font(x(13, .medium)).foregroundStyle(ink2)
      Spacer(minLength: 0)
      if !full {
        HStack {
          Spacer()
          Link(destination: URL(string: "daur://water?homeWidget")!) {
            Image(systemName: "plus").font(.system(size: 18, weight: .bold)).foregroundStyle(onAccent)
              .frame(width: 44, height: 44).background(accent, in: Circle()).widgetAccentable()
          }
          .accessibilityLabel(day.word("glass", "Add a glass"))
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

struct DaurWaterWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "DaurWaterWidget", provider: DayProvider()) { e in
      WaterView(day: e.day)
        .containerBackground(for: .widget) {
          ZStack { card; WaterLine(frac: Double(e.day.water) / Double(e.day.waterGoal)).fill(soft) }
        }
        // a small widget is one tap target, so the whole card adds the glass
        .widgetURL(URL(string: e.day.water >= e.day.waterGoal ? "daur://open?homeWidget" : "daur://water?homeWidget"))
    }
    .configurationDisplayName("Daur · Water").description("Water today, with a + glass button.")
    .supportedFamilies([.systemSmall])
  }
}

struct DaurMealWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "DaurMealWidget", provider: DayProvider()) { e in
      MealView(day: e.day, at: e.date).containerBackground(card, for: .widget)
    }
    .configurationDisplayName("Daur · Next meal").description("Your next meal, with a Log button.")
    .supportedFamilies([.systemMedium, .accessoryRectangular])
  }
}

struct MealView: View {
  @Environment(\.widgetFamily) var family
  let day: Day
  let at: Date
  var body: some View {
    if family == .accessoryRectangular {
      VStack(alignment: .leading, spacing: 1) {
        Text(day.mealTitle).font(x(15, .bold)).widgetAccentable()
        Text(day.mealWhen).font(.system(size: 13, weight: .semibold))
        Text(day.mealSub).font(.system(size: 12)).opacity(0.75).lineLimit(1)
      }
    } else {
      VStack(alignment: .leading, spacing: 2) {
        HStack {
          Text(day.mealDone ? day.mealCap : day.word("next", "Next · \(day.mealWhen)"))
          Spacer()
          Text(day.dayLine)
        }
        .font(x(13, .medium)).foregroundStyle(ink2).lineLimit(1).minimumScaleFactor(0.8)
        Group {
          Text(day.mealTitle).font(x(25)).foregroundStyle(ink).minimumScaleFactor(0.7).padding(.top, 2)
          Text(day.mealSub).font(x(14, .medium)).foregroundStyle(ink2).minimumScaleFactor(0.8)
        }
        .lineLimit(1).padding(.trailing, 80) // Dau's place
        Spacer(minLength: 4)
        HStack(spacing: 14) {
          MealSteps(day: day).frame(maxWidth: 190)
          Spacer(minLength: 0)
          if !day.mealDone {
            Link(destination: URL(string: "daur://meal?homeWidget")!) {
              Text(day.mealBtn).font(x(16, .bold)).foregroundStyle(onAccent)
                .frame(minWidth: 76, minHeight: 44).background(accent, in: Capsule()).widgetAccentable()
            }
          }
        }
      }
      .overlay(alignment: .bottomTrailing) {
        Bird(day: day, at: at, size: day.mealDone ? 76 : 56)
          .padding(.trailing, day.mealDone ? 0 : 10).padding(.bottom, day.mealDone ? -4 : 41)
          .allowsHitTesting(false)
      }
    }
  }
}

struct WalkView: View {
  let day: Day
  var body: some View {
    GeometryReader { g in
      let size = min(g.size.width, g.size.height)
      ZStack {
        RingView(frac: day.hasSteps ? Double(day.steps) / Double(day.target) : 0, width: size * 0.095, gap: true)
        VStack(spacing: 0) {
          Text(day.hasSteps ? day.steps.formatted() : "–").font(x(size * 0.225)).monospacedDigit().foregroundStyle(ink)
          Text(day.word("steps", "steps")).font(x(13, .medium)).foregroundStyle(ink2)
        }
        .lineLimit(1).minimumScaleFactor(0.6).frame(width: size * 0.68)
        Text(day.walkSub).font(x(12.5, .bold)).foregroundStyle(accent).lineLimit(1).minimumScaleFactor(0.7)
          .frame(width: size * 0.66).offset(y: size * 0.4)
      }
      .frame(width: size, height: size).position(x: g.size.width / 2, y: g.size.height / 2 + 4)
    }
  }
}

struct DaurWalkWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "DaurWalkWidget", provider: DayProvider()) { e in
      WalkView(day: e.day).containerBackground(card, for: .widget)
    }
    .configurationDisplayName("Daur · Walk").description("Steps today against this week's target.")
    .supportedFamilies([.systemSmall])
  }
}

// MARK: - Live Activity: rest timer and treadmill (Lock Screen + Dynamic Island)

// Name must be exactly this for the live_activities plugin.
struct LiveActivitiesAppAttributes: ActivityAttributes, Identifiable {
  public typealias LiveDeliveryData = ContentState
  public struct ContentState: Codable, Hashable {}
  var id = UUID()
}

extension LiveActivitiesAppAttributes {
  func prefixedKey(_ key: String) -> String { "\(id)_\(key)" }
}

private struct WorkoutLive {
  let kind, title, sub, label: String
  let end, start: Date
  let paused: Bool
  let elapsed: Int
  let total: Double

  init(_ a: LiveActivitiesAppAttributes) {
    let d = UserDefaults(suiteName: appGroup)
    kind = d?.string(forKey: a.prefixedKey("kind")) ?? "rest"
    title = d?.string(forKey: a.prefixedKey("title")) ?? "Daur"
    sub = d?.string(forKey: a.prefixedKey("sub")) ?? ""
    label = d?.string(forKey: a.prefixedKey("label")) ?? (kind == "rest" ? "Rest" : kind == "fast" ? "Fasting" : "Treadmill")
    end = Date(timeIntervalSince1970: d?.double(forKey: a.prefixedKey("end")) ?? 0)
    start = Date(timeIntervalSince1970: d?.double(forKey: a.prefixedKey("start")) ?? 0)
    paused = (d?.integer(forKey: a.prefixedKey("paused")) ?? 0) == 1
    elapsed = d?.integer(forKey: a.prefixedKey("elapsed")) ?? 0
    total = max(1, d?.double(forKey: a.prefixedKey("total")) ?? 90)
  }

  /// How far round the ring: rest = time used; fast = share of the goal; treadmill = within the 400 m.
  var progress: Double {
    kind == "rest"
      ? min(1, max(0, 1 - end.timeIntervalSinceNow / total))
      : kind == "fast" ? min(1, max(0, -start.timeIntervalSinceNow / total)) : 0.25
  }

  /// The ring, or for a fast a bar that fills to the goal on its own (no updates needed).
  @ViewBuilder var gauge: some View {
    if kind == "fast" {
      ProgressView(timerInterval: start...max(end, start.addingTimeInterval(1)), countsDown: false) {
        EmptyView()
      } currentValueLabel: {
        EmptyView()
      }
      .tint(accent)
    } else {
      RingView(frac: progress, width: 5)
    }
  }

  @ViewBuilder var clock: some View {
    if kind == "rest" {
      Text(timerInterval: Date()...max(end, Date()), countsDown: true)
    } else if paused {
      Text(String(format: "%d:%02d", elapsed / 60, elapsed % 60))
    } else {
      Text(start, style: .timer)
    }
  }

  var glyph: some View {
    Group {
      if kind == "fast" {
        Image(systemName: "hourglass")
      } else if kind == "rest" {
        Image(systemName: "timer")
      } else {
        Image(systemName: "figure.run")
      }
    }
    .foregroundStyle(islandGreen)
  }
}

// the Dynamic Island is always black
private let islandGreen = Color(red: 0x5E / 255, green: 0xD1 / 255, blue: 0x99 / 255)

struct DaurLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: LiveActivitiesAppAttributes.self) { context in
      let w = WorkoutLive(context.attributes)
      HStack(spacing: 12) {
        w.gauge.frame(width: w.kind == "fast" ? 64 : 42, height: 42)
        VStack(alignment: .leading, spacing: 2) {
          Text(w.label).font(x(20)).foregroundStyle(ink)
          Text(w.sub).font(.system(size: 13)).foregroundStyle(ink2).lineLimit(2)
        }
        Spacer(minLength: 4)
        w.clock.font(x(32)).monospacedDigit().foregroundStyle(accent).multilineTextAlignment(.trailing).frame(maxWidth: 120)
      }
      .padding(16)
      .activityBackgroundTint(card)
      .activitySystemActionForegroundColor(ink)
    } dynamicIsland: { context in
      let w = WorkoutLive(context.attributes)
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) { w.gauge.frame(width: w.kind == "fast" ? 72 : 46, height: 46) }
        DynamicIslandExpandedRegion(.center) {
          Text(w.label).font(.headline).frame(maxWidth: .infinity, alignment: .leading)
        }
        DynamicIslandExpandedRegion(.trailing) { w.clock.font(x(28)).monospacedDigit().foregroundStyle(islandGreen) }
        DynamicIslandExpandedRegion(.bottom) { Text(w.sub).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
      } compactLeading: {
        w.glyph
      } compactTrailing: {
        w.clock.monospacedDigit().frame(maxWidth: 52).foregroundStyle(islandGreen)
      } minimal: {
        w.glyph
      }
      .widgetURL(URL(string: "daur://open?homeWidget"))
    }
  }
}

@main
struct DaurWidgets: WidgetBundle {
  var body: some Widget {
    DaurWidget()
    DaurWaterWidget()
    DaurMealWidget()
    DaurWalkWidget()
    DaurLiveActivity()
  }
}
