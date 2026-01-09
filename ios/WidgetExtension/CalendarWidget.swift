import WidgetKit
import SwiftUI

struct CalendarProvider: TimelineProvider {
    func placeholder(in context: Context) -> CalendarEntry {
        CalendarEntry(
            date: Date(),
            monthName: "January",
            year: 2026,
            selectedDates: [:],
            currentDay: 1,
            imagePath: nil,
            imageRotation: 0.0,
            imageScale: 1.0,
            imageOffset: (0.0, 0.0)
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (CalendarEntry) -> ()) {
        let entry = CalendarEntry(
            date: Date(),
            monthName: "January",
            year: 2026,
            selectedDates: ["2026-01-10": "Personal", "2026-01-15": "Professional"],
            currentDay: 1,
            imagePath: nil,
            imageRotation: 0.0,
            imageScale: 1.0,
            imageOffset: (0.0, 0.0)
        )
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CalendarEntry>) -> ()) {
        let currentDate = Date()
        let calendar = Calendar.current
        
        let month = calendar.component(.month, from: currentDate)
        let year = calendar.component(.year, from: currentDate)
        let day = calendar.component(.day, from: currentDate)
        
        let monthName = getMonthName(month)
        
        let selectedDates = SharedDataModel.getCalendarData()
        let imagePath = SharedDataModel.getCalendarImagePath()
        let imageRotation = SharedDataModel.getCalendarImageRotation()
        let imageScale = SharedDataModel.getCalendarImageScale()
        let imageOffset = SharedDataModel.getCalendarImageOffset()
        
        let entry = CalendarEntry(
            date: currentDate,
            monthName: monthName,
            year: year,
            selectedDates: selectedDates,
            currentDay: day,
            imagePath: imagePath,
            imageRotation: imageRotation,
            imageScale: imageScale,
            imageOffset: imageOffset
        )
        
        var entries: [CalendarEntry] = [entry]
        
        if let nextMonth = calendar.date(byAdding: .month, value: 1, to: currentDate) {
            let nextMonthNum = calendar.component(.month, from: nextMonth)
            let nextYear = calendar.component(.year, from: nextMonth)
            let nextMonthName = getMonthName(nextMonthNum)
            let nextSelectedDates = SharedDataModel.getCalendarData()
            let nextImagePath = SharedDataModel.getCalendarImagePath()
            let nextImageRotation = SharedDataModel.getCalendarImageRotation()
            let nextImageScale = SharedDataModel.getCalendarImageScale()
            let nextImageOffset = SharedDataModel.getCalendarImageOffset()
            
            entries.append(CalendarEntry(
                date: nextMonth,
                monthName: nextMonthName,
                year: nextYear,
                selectedDates: nextSelectedDates,
                currentDay: 1,
                imagePath: nextImagePath,
                imageRotation: nextImageRotation,
                imageScale: nextImageScale,
                imageOffset: nextImageOffset
            ))
        }
        
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 15, to: currentDate)!
        let timeline = Timeline(entries: entries, policy: .after(nextUpdate))
        completion(timeline)
    }
    
    private func getMonthName(_ month: Int) -> String {
        let months = ["January", "February", "March", "April", "May", "June",
                     "July", "August", "September", "October", "November", "December"]
        return months[month - 1]
    }
}

struct CalendarEntry: TimelineEntry {
    let date: Date
    let monthName: String
    let year: Int
    let selectedDates: [String: String]
    let currentDay: Int
    let imagePath: String?
    let imageRotation: Double
    let imageScale: Double
    let imageOffset: (x: Double, y: Double)
}

struct CalendarWidgetEntryView: View {
    var entry: CalendarProvider.Entry
    @Environment(\.widgetFamily) var family

    var body: some View {
        GeometryReader { proxy in
            let topHeight = proxy.size.height * 0.4
            let bottomHeight = proxy.size.height * 0.6
            VStack(spacing: 0) {
                // Top 40% – month image
                ZStack(alignment: .topTrailing) {
                    monthImageView
                        .frame(height: topHeight)
                        .clipped()
                }

                // Bottom 60% – header + calendar grid
                ZStack {
                    Color.white
                    VStack(spacing: 6) {
                        Text("\(entry.monthName) \(entry.year)")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(Color(.darkGray))

                        // Day headers
                        HStack(spacing: 0) {
                            ForEach(["S", "M", "T", "W", "T", "F", "S"], id: \.self) { day in
                                Text(day)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Color(.darkGray))
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.horizontal, 8)

                        calendarGrid
                            .padding(.horizontal, 8)
                    }
                }
                .frame(height: bottomHeight)
            }
        }
        .containerBackground(.clear, for: .widget)
    }
    
    private func getCategoryForDay(_ day: Int) -> String? {
        let month = getMonthNumber(entry.monthName)
        let dateString = String(format: "%d-%02d-%02d", entry.year, month, day)
        return entry.selectedDates[dateString]
    }
    
    private func getMonthNumber(_ monthName: String) -> Int {
        let months = ["January", "February", "March", "April", "May", "June",
                     "July", "August", "September", "October", "November", "December"]
        return (months.firstIndex(of: monthName) ?? 0) + 1
    }
}

// MARK: - Subviews & Helpers
extension CalendarWidgetEntryView {
    private var monthImageView: some View {
        Group {
            if let imagePath = entry.imagePath, FileManager.default.fileExists(atPath: imagePath) {
                // Load and display the uploaded image with transformations
                Image(uiImage: loadImage(from: imagePath))
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .rotationEffect(.degrees(entry.imageRotation))
                    .scaleEffect(entry.imageScale)
                    .offset(x: entry.imageOffset.x, y: entry.imageOffset.y)
            } else {
                // Fallback gradient
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color(red: 0.95, green: 0.95, blue: 0.95),
                        Color(red: 0.85, green: 0.85, blue: 0.85)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }
    
    private func loadImage(from path: String) -> UIImage {
        if let image = UIImage(contentsOfFile: path) {
            return image
        }
        return UIImage(systemName: "photo") ?? UIImage()
    }

    private var calendarGrid: some View {
        let month = getMonthNumber(entry.monthName)
        let year = entry.year
        let totalDays = daysIn(month: month, year: year)
        let firstOffset = firstWeekdayOffset(month: month, year: year)

        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
            // Leading blanks
            ForEach(0..<firstOffset, id: \.self) { _ in
                Color.clear
                    .frame(height: 24)
            }
            // Days
            ForEach(1...totalDays, id: \.self) { day in
                CalendarDayView(
                    day: day,
                    isCurrentDay: day == entry.currentDay && month == Calendar.current.component(.month, from: Date()) && year == Calendar.current.component(.year, from: Date()),
                    category: getCategoryForDay(day),
                    month: month,
                    year: year
                )
            }
            // Trailing blanks to fill 6x7 grid
            let filled = firstOffset + totalDays
            let remaining = max(0, (7 * 6) - filled)
            ForEach(0..<remaining, id: \.self) { _ in
                Color.clear
                    .frame(height: 24)
            }
        }
    }

    private func daysIn(month: Int, year: Int) -> Int {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        let calendar = Calendar.current
        let date = calendar.date(from: comps) ?? Date()
        return calendar.range(of: .day, in: .month, for: date)?.count ?? 30
    }

    private func firstWeekdayOffset(month: Int, year: Int) -> Int {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = 1
        let calendar = Calendar.current
        let date = calendar.date(from: comps) ?? Date()
        let weekday = calendar.component(.weekday, from: date)
        return (weekday - 1)
    }
}

struct CalendarDayView: View {
    let day: Int
    let isCurrentDay: Bool
    let category: String?
    let month: Int
    let year: Int
    
    var body: some View {
        Text("\(day)")
            .font(.system(size: 12, weight: isCurrentDay ? .bold : .medium))
            .foregroundColor(textColor)
            .frame(width: 24, height: 24)
            .background(backgroundColor)
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }
    
    private var backgroundColor: Color {
        if let category = category {
            return getCategoryColor(category)
        } else if isCurrentDay {
            return Color.black.opacity(0.8)
        } else {
            return Color.white.opacity(0.9)
        }
    }
    
    private var textColor: Color {
        if category != nil || isCurrentDay {
            return .white
        } else {
            return .black
        }
    }
    
    private func getCategoryColor(_ category: String) -> Color {
        switch category {
        case "Personal": return Color(red: 1.0, green: 0.70, blue: 0.73) // Soft pink
        case "Professional": return Color(red: 0.73, green: 0.88, blue: 1.0) // Soft blue
        case "Finance": return Color(red: 1.0, green: 0.87, blue: 0.73) // Soft peach
        case "Health": return Color(red: 0.73, green: 1.0, blue: 0.79) // Soft green
        default: return Color.black
        }
    }
}

struct CalendarWidget: Widget {
    let kind: String = "CalendarWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CalendarProvider()) { entry in
            CalendarWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Calendar")
        .description("View your calendar with events and custom image.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

#Preview(as: .systemMedium) {
    CalendarWidget()
} timeline: {
    CalendarEntry(
        date: .now,
        monthName: "January",
        year: 2026,
        selectedDates: [
            "2026-01-10": "Personal",
            "2026-01-15": "Professional",
            "2026-01-20": "Health"
        ],
        currentDay: 10,
        imagePath: nil,
        imageRotation: 0.0,
        imageScale: 1.0,
        imageOffset: (0.0, 0.0)
    )
}


