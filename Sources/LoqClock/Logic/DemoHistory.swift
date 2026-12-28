import Foundation

enum DemoHistory {
    static func entries(relativeTo now: Date, calendar: Calendar, settings: AppSettings) -> [WorkDayEntry] {
        let balancePattern = [-90, -45, -20, 0, 25, 50, 80]
        let standardLunchPattern = [30, 45, 60, 60, 45]
        let startHourPattern = [7, 8, 8, 9, 8, 7]
        let startMinutePattern = [45, 0, 15, 30, 50, 10]
        let demoLengthInDays = 160

        return (1...demoLengthInDays).reversed().compactMap { daysAgo in
            guard let date = calendar.date(byAdding: .day, value: -daysAgo, to: now) else {
                return nil
            }

            let weekday = calendar.component(.weekday, from: date)
            let isWeekend = weekday == 1 || weekday == 7
            if isWeekend || daysAgo % 11 == 0 {
                return nil
            }

            let day = LocalDay(date: date, calendar: calendar)
            let isShortDay = daysAgo % 17 == 0 || daysAgo % 29 == 0
            let targetMinutes = isShortDay ? 240 : settings.defaultTargetWorkDurationMinutes
            let lunchMinutes = isShortDay ? 30 : standardLunchPattern[daysAgo % standardLunchPattern.count]
            let balanceMinutes = isShortDay
                ? [-30, 0, 20][daysAgo % 3]
                : balancePattern[daysAgo % balancePattern.count]
            let additionalBreaks = daysAgo % 6 == 0 ? [WorkBreak(name: "Coffee", durationMinutes: 15)] : []
            let netWorkedMinutes = max(90, targetMinutes + balanceMinutes)
            let grossWorkedMinutes = netWorkedMinutes + lunchMinutes + additionalBreaks.reduce(0) { $0 + $1.durationMinutes }

            var startComponents = calendar.dateComponents([.year, .month, .day], from: date)
            startComponents.hour = startHourPattern[daysAgo % startHourPattern.count]
            startComponents.minute = startMinutePattern[daysAgo % startMinutePattern.count]
            startComponents.second = 0

            guard let startTime = calendar.date(from: startComponents),
                  let endTime = calendar.date(byAdding: .minute, value: grossWorkedMinutes, to: startTime) else {
                return nil
            }

            let note: String? = switch daysAgo % 8 {
            case 0:
                "Deep focus day"
            case 3:
                "Several meetings"
            case 5:
                "Shorter day"
            default:
                nil
            }

            return WorkDayEntry(
                date: day,
                startTime: startTime,
                endTime: endTime,
                timezoneIdentifier: TimeZone.current.identifier,
                targetWorkDurationMinutes: targetMinutes,
                lunchDurationMinutes: lunchMinutes,
                additionalBreaks: additionalBreaks,
                notes: note,
                createdAt: startTime,
                updatedAt: endTime
            )
        }
    }
}
