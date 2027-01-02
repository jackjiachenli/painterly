/// These must be in the same order as Season in Shaders/Scene.metal.
enum Season: String, CaseIterable {
    case summer, autumn, winter, spring

    /// Typical clock times in the middle of the United States, to the nearest half hour.
    private var sun: (rises: Double, sets: Double) {
        switch self {
        case .summer: (5.5, 20.5)
        case .autumn: (7, 18.5)
        case .winter: (7, 17)
        case .spring: (6.5, 19.5)
        }
    }

    /// Stretches the day and the night so that the sun always rises at 6 and sets at 18. Scenes can then
    /// follow the sun without knowing how long the days are.
    func sunHour(at hour: Double) -> Double {
        let dayLength = sun.sets - sun.rises
        if hour >= sun.rises && hour <= sun.sets {
            return 6 + 12 * (hour - sun.rises) / dayLength
        }
        let sinceSunset = hour > sun.sets ? hour - sun.sets : hour + 24 - sun.sets
        return (18 + 12 * sinceSunset / (24 - dayLength)).truncatingRemainder(dividingBy: 24)
    }
}
