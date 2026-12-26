<p align="center"><img src="docs/hero.png" alt="The MarkoVox icon next to the app recording, with seven lines moving to a voice"></p>

MarkoVox is an iPhone keyboard you can talk to. Tap the dictate button in any app, say what you want, and the text lands at your cursor. When you'd rather type, it works like the keyboard you're used to, swiping included.

It runs on your own free [Groq](https://groq.com) key. There's no subscription and no MarkoVox account.

**[Download](https://github.com/mdnmrkvc/MarkoVox/raw/main/download/MarkoVox.ipa)** · [Get a free key](#get-a-free-groq-key) · [Free limits](#what-free-gets-you) · [Install](#install) · [Privacy](#privacy)

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/lines-dark.svg"><img src="docs/lines-light.svg" width="620" alt=""></picture></p>

<p align="center"><picture><source media="(prefers-reduced-motion: reduce)" srcset="docs/screens.png"><img src="docs/screens.gif" alt="Animated illustration of three screens: choosing a style, recording with lines that follow a voice, and dictating from the keyboard"></picture></p>

## What it does

- **Dictates inside the keyboard.** You stay in the app you're writing in.
- **Three styles.** Formal has full punctuation, Casual drops the final period, and lowercase drops capitals too.
- **Cleans up as it goes.** It removes "um" and "uh", repeated words and extra spaces. Say "new line", "new paragraph", "bullet point" or "question mark" to format.
- **Speaks emoji.** Say "fire emoji" and you get 🔥, or "three fire emojis" for 🔥🔥🔥. Type a word like "pizza" and 🍕 shows up in the suggestions.
- **Fixes what you take back.** "Let's meet Saturday, no, Sunday" comes out as "Let's meet Sunday."
- **Learns your words.** Add names and terms to the dictionary so they're spelled your way.
- **Types and swipes.** English word suggestions, held keys for accents, a comet trail behind your swipe, and a space bar you can hold to move the cursor.
- **Forgives sloppy thumbs.** Auto-correct looks at where you tapped and the word before, fixes missed spaces, and shows what it's about to change. It stops correcting words you keep.
- **Keeps trying the mic.** If it doesn't start, such as while AirPods are connecting, MarkoVox tries again.
- **Undoes in one tap.** The last dictation comes back out.
- **Keeps your history.** Your last 100 dictations are in the app.

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/lines-dark.svg"><img src="docs/lines-light.svg" width="620" alt=""></picture></p>

## Get a free Groq key

Groq turns your speech into text. You need your own key, it takes about two minutes, and there's no credit card.

1. Go to **[console.groq.com](https://console.groq.com)** and sign up with your email, Google or GitHub.
2. Open **[API Keys](https://console.groq.com/keys)**.
3. Tap **Create API Key**, name it something like `MarkoVox`, and confirm.
4. **Copy the key right away.** It starts with `gsk_`, and Groq only shows it once. If you lose it, delete it and make another.
5. Go back to MarkoVox and tap **Paste key** in the setup. You're set when it says "Works". To change the key later, open **Settings > Setup > Groq key**.

Treat the key like a password. If it ever gets out, delete it on the API Keys page and make a new one.

## What free gets you

These are Groq's free limits for the speech model MarkoVox uses, `whisper-large-v3-turbo`, as of December 2026:

| Limit | Free plan | In practice |
| --- | --- | --- |
| Audio per day | 2 hours | About 18,000 spoken words |
| Audio per hour | 30 minutes | About 4,500 spoken words |
| Dictations per day | 100 | One every 10 minutes for 16 hours |
| Dictations per minute | 10 | One every 6 seconds |
| Size of one dictation | 25 MB | About 13 minutes of talking |

**In everyday use, it's genuinely hard to run out.** Two hours of audio is a lot of talking: to use it up within 100 dictations, every one would have to run over a minute.

The limit you're most likely to meet is the 100 dictations, if you send short texts all day. Each dictation counts as one, however long you talk, so saying a whole message in one go stretches it furthest.

**If you do reach a limit**, MarkoVox says "Groq limit reached, wait a moment" and dictation pauses until Groq lets you back in. Nothing gets charged on the free plan. Typing and swiping don't use Groq, so they keep working.

A few things to know:

- Limits belong to your Groq account, so a second key doesn't add more, and other apps using the same account share them.
- "Fix spoken corrections" uses a second Groq model, `openai/gpt-oss-120b`, with its own free limit of 100 requests a day. It only runs when you seem to correct yourself. If it's unavailable, you get your words as you said them.
- Groq can change these numbers. See [Groq's rate limits](https://console.groq.com/docs/rate-limits), or [your own account's](https://console.groq.com/settings/limits).

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/lines-dark.svg"><img src="docs/lines-light.svg" width="620" alt=""></picture></p>

## Install

You need an iPhone on iOS 16 or later and an app that signs and installs IPA files. MarkoVox is tested with FlareStore. It isn't on the App Store.

1. Download **[MarkoVox.ipa](https://github.com/mdnmrkvc/MarkoVox/raw/main/download/MarkoVox.ipa)** (version 1.0.5, build 41).
2. Sign and install it with your signing app. Keep the keyboard extension if it asks.
3. Open MarkoVox. A four-step setup walks you through it:
   1. Get your [Groq key](#get-a-free-groq-key) and paste it.
   2. Allow the microphone.
   3. Add the keyboard and turn on **Allow Full Access**, which it needs to reach Groq. If iPhone Settings opens in the wrong place, go to **General > Keyboard > Keyboards**.
   4. Try dictating right there.
4. In any app, hold the globe key and pick MarkoVox.

**If the keyboard asks for your key:** some signing apps stop the app and keyboard from sharing it. In MarkoVox, open **Settings > Setup > Groq key**, tap **Copy key for keyboard**, then tap **Paste** on the keyboard.

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/lines-dark.svg"><img src="docs/lines-light.svg" width="620" alt=""></picture></p>

## Privacy

- Your recordings go straight from your iPhone to Groq, with your key. MarkoVox has no server of its own.
- When a dictation has a spoken correction to fix, its text goes to Groq too. You can turn that off in **Settings > Dictation**.
- What you type and swipe stays on your phone.
- Your key, dictionary and history are stored on your phone.
- Groq says it doesn't keep what you send by default, though it may keep logs for up to 30 days to fix errors or look into abuse. You can turn that off in [Data Controls](https://console.groq.com/settings/data-controls). Details are in [Groq's data policy](https://console.groq.com/docs/your-data).

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/lines-dark.svg"><img src="docs/lines-light.svg" width="620" alt=""></picture></p>

## Build it yourself

MarkoVox builds on Linux, with no Mac needed. This was checked on Ubuntu 24.04.

```bash
git clone https://github.com/mdnmrkvc/MarkoVox && cd MarkoVox
pip install pillow

# Swift compiler for iPhone (650 MB)
mkdir -p tc sdks
curl -L https://github.com/kabiroberai/swift-toolchain-linux/releases/download/v2.3.0/swift-5.8-ubuntu22.04.tar.xz | tar -xJ -C tc

# iPhone SDK
git clone --depth 1 --filter=blob:none --sparse https://github.com/theos/sdks /tmp/sdks
git -C /tmp/sdks sparse-checkout set iPhoneOS16.5.sdk
mv /tmp/sdks/iPhoneOS16.5.sdk sdks/

python3 build.py
```

You get an unsigned `MarkoVox.ipa`. To use your own app ID, change `ID` near the top of `build.py`.

| Folder | What's in it |
| --- | --- |
| `app/LocalWhisper` | The app: home, history, dictionary, settings |
| `app/LocalWhisperKeyboard` | The keyboard: keys, swiping, auto-correct |
| `app/Shared` | Recording, Groq, text cleanup, the voice lines |
| `download` | The ready-made app |
| `test` | Checks for typing, cleanup, emoji, audio, the mic, the cursor and the voice lines |

## Credits

Designed and made by Medin Markovic. The look, the typing and swiping, the voice lines and the Groq dictation are MarkoVox's own.

The in-keyboard recording and some of the groundwork come from [LocalWhisper](https://github.com/barronlroth/localwhisper) by Barron Roth.

[MIT license](LICENSE). The word lists and emoji names have their own, listed in [THIRD_PARTY.md](THIRD_PARTY.md). MarkoVox isn't affiliated with Groq or Apple.
