import SwiftUI
import WidgetKit

@main
struct LogiverseWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        TodayLiveActivity()
    }
}

/// The widgets' colours: the app's night sky and its violet.
enum WidgetStyle {
    static let night = LinearGradient(colors: [Color(red: 0.09, green: 0.07, blue: 0.22),
                                               Color(red: 0.03, green: 0.02, blue: 0.09)],
                                      startPoint: .top, endPoint: .bottom)
    static let violet = Color(red: 0.69, green: 0.58, blue: 1.0)
    static let today = URL(string: "logiverse://today")
}
