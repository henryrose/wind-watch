import Foundation

extension Copy {
    /// The Text to Sail screen (docs/capabilities/text-to-sail-subscribe.md). Every string is the web page's
    /// (`web/text2sail/index.html`), word for word; `TextToSailCopyTests` fails when they drift (refresh the test
    /// copy with `tools/sync-t2s-copy.sh`). The app never learns whether you subscribed: it only opens Messages.
    public enum TextToSail {
        public static let number = "+18773606751"
        public static let numberDisplay = "(877) 360-6751"

        /// `sms:+18773606751&body=SAIL`. iOS reads `&body=` straight after the number; the web's `?&body=`
        /// form is for Android and stays out of the app.
        public static func smsURL(body: String = "SAIL") -> URL {
            let encoded = body.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? body
            return URL(string: "sms:\(number)&body=\(encoded)")!
        }

        public static let headline = "Get on the water together."
        public static let lede = "A text-message list for Port Townsend small-boat sailors. A sailor texts when they're heading out; subscribers get one short text and can reply to join."
        public static let button = "Text SAIL to \(numberDisplay)"
        /// The carrier disclosure, directly under the button.
        public static let fine = "We'll ask what name other sailors should see, then confirm your subscription. Message frequency varies. Message and data rates may apply. Reply STOP to unsubscribe or HELP for help at any time."
        /// The no-SMS variant (iPad, no SIM): the button copies the number instead.
        public static let copyNumber = "Copy \(numberDisplay)"
        public static let copied = "Number copied"

        public struct Step: Equatable, Sendable {
            public let title: String
            public let body: String
        }

        public static let stepsTitle = "How it works"
        public static let steps: [Step] = [
            Step(title: "Subscribe", body: "Text SAIL to the number above (any message works, SAIL is just easiest). You'll be asked for a display name and then get a confirmation text."),
            Step(title: "Hear about sails", body: "When a subscriber posts an outing (\"going out 5:30 tomorrow, room for 1\"), everyone else gets one text with the time, place, open spots and the wind and tide forecast."),
            Step(title: "Reply to join", body: "Reply with the code in the text (for example J1) to join. You'll only hear more about that sail if it changes or is cancelled."),
        ]
        public static let allCommands = "All commands →"

        public struct Receive: Equatable, Sendable {
            /// The bold lead-in.
            public let lead: String
            /// The rest of the bullet, starting with its punctuation (`: at most …` or `, like …`).
            public let rest: String
        }

        public static let receiveTitle = "What you'll receive"
        public static let receive: [Receive] = [
            Receive(lead: "New sail announcements", rest: ": at most 2 per day, never between 9pm and 7am. Late-night posts wait until morning."),
            Receive(lead: "Updates for sails you've joined", rest: ": time changes, cancellations and who else is going."),
            Receive(lead: "Replies to your own texts", rest: ", like confirmations and the list of upcoming sails."),
        ]
        public static let receiveNote = "We never send advertising or marketing, and we never text people who haven't subscribed."

        public static let webURL = URL(string: "https://wind.watch/text2sail/")!
        public static let commandsURL = URL(string: "https://wind.watch/text2sail/terms.html#commands")!
        public static let termsURL = URL(string: "https://wind.watch/text2sail/terms.html")!
        public static let privacyURL = URL(string: "https://wind.watch/text2sail/privacy.html")!
    }
}
