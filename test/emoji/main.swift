import Foundation
var bad = 0
func say(_ raw: String, _ want: String, _ mode: TranscriptionMode = .casual) {
    let got = TextCleanup.clean(raw, mode: mode, dictionary: [], context: nil, smartSpacing: true)
    if got != want { bad += 1; print("FAIL", raw, "->", got, "| wanted", want) }
}
say("Pizza emoji.", "🍕"); say("See you tonight, pizza emoji.", "See you tonight 🍕"); say("See you tonight. Pizza emoji.", "See you tonight. 🍕")
say("See you tonight pizza emoji", "See you tonight 🍕"); say("Happy birthday, party popper emoji, see you soon.", "Happy birthday 🎉 see you soon")
say("That's hilarious, crying laughing emoji.", "That's hilarious 😂"); say("Great job, thumbs up emoji!", "Great job 👍!"); say("Three fire emojis.", "🔥🔥🔥"); say("Let's go 2 rocket emojis", "Let's go 🚀🚀")
say("Love you, heart emoji, heart emoji.", "Love you ❤️ ❤️"); say("Albanian flag emoji.", "🇦🇱"); say("Montenegro flag emoji", "🇲🇪"); say("Thinking face emoji", "🤔"); say("Hundred emoji.", "💯")
say("I love the pizza emoji.", "I love the pizza emoji"); say("What does this skull emoji mean?", "What does this skull emoji mean?"); say("Send me an emoji.", "Send me an emoji"); say("Which emoji do you like?", "Which emoji do you like?")
say("I had pizza for dinner.", "I had pizza for dinner"); say("Good night, moon emoji.", "good night 🌙", .veryCasual); say("Good night, moon emoji.", "Good night 🌙", .formal); say("Okay, purple blob emoji.", "Okay, purple blob emoji")
func type(_ w: String, _ want: String?) { if EmojiWords.suggestion(for: w) != want { bad += 1; print("FAIL typing", w, EmojiWords.suggestion(for: w) ?? "nil") } }
type("pizza", "🍕"); type("Pizza", "🍕"); type("tacos", "🌮"); type("coffee", "☕"); type("birthday", "🎂"); type("lol", "😂"); type("fire", "🔥")
for w in ["the", "like", "work", "time", "man", "check", "okay", "is", "class", "watch", "right", "call", "home"] { type(w, nil) }
if !EmojiWords.isEmoji("🍕") || !EmojiWords.isEmoji("❤️") || EmojiWords.isEmoji("a") || EmojiWords.isEmoji("1") { bad += 1; print("FAIL isEmoji") }
let t = Date(); for _ in 0..<1000 { _ = EmojiWords.suggestion(for: "pizza") }; if Date().timeIntervalSince(t) > 0.05 { print("slow") }
print(bad == 0 ? "all pass" : "\(bad) failed")
