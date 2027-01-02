<p align="center">
  <img src="docs/images/samantha.gif" width="100%" alt="Samantha's ribbon turning on a coral background">
</p>

<h1 align="center">Samantha</h1>

<p align="center">
  <strong>Your own AI at home.</strong><br>
  A voice assistant that lives on your Mac, uses your apps and answers you on any device.
</p>

<p align="center">
  <a href="../../releases/latest/download/Samantha.dmg"><img src="https://img.shields.io/badge/Download_for_Mac-D64038?style=for-the-badge&logo=apple&logoColor=white" alt="Download for Mac"></a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-15%2B-555?logo=apple&logoColor=white" alt="macOS 15 or later">
  <img src="https://img.shields.io/badge/Apple_silicon-M1_and_later-555" alt="Apple silicon">
  <img src="https://img.shields.io/badge/language-English-555" alt="English only">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/licence-MIT-555" alt="MIT licence">
</p>

<br>

Say **“Hey Samantha”** and ask. She answers out loud, works in your apps, and asks before anything risky.

Named after the voice in Spike Jonze's film *Her*. A free, open-source alternative to OpenAI's Skydive.

## Contents

- **Start:** [Your own AI at home](#your-own-ai-at-home) · [Install](#install) · [Setup](#setup)
- **What she does:** [Features](#features) · [AI](#ai) · [Characters](#characters) · [Remote](#remote) · [Schedule](#schedule) · [Any app](#any-app) · [Voice and typing](#voice-and-typing) · [Commands](#commands) · [Face to Face](#face-to-face) · [Memory](#memory)
- **Trust:** [Safety](#safety) · [Privacy](#privacy) · [How she sees your Mac](#how-she-sees-your-mac)
- **Reference:** [Menu bar](#menu-bar) · [Settings](#settings) · [Troubleshooting](#troubleshooting) · [Build from source](#build-from-source) · [Origin](#origin) · [Licence](#licence)

## Your own AI at home

Keep Samantha on a Mac that stays on, like a Mac mini. Talk to her in the room, or from your phone, tablet or another computer, with [Remote](#remote).

With a model on your Mac, nothing goes to an AI cloud, and there's no AI bill.

If your Mac can't run one, we recommend [Venice](https://venice.ai). Its private models keep nothing you say, and the others never see your account. Or use your ChatGPT, Claude or Grok plan, or your own key for Claude, DeepSeek, Grok or OpenAI.

<p align="center">
  <img src="docs/images/own-ai-at-home.webp" width="100%" alt="With your passkey, a phone, a tablet and another computer reach your Mac at home through Remote, a direct and encrypted link. On the Mac, Samantha hears you, talks back, thinks with your model there, through Ollama, LM Studio or llama.cpp, and works in your apps.">
</p>

1. Connect a [model on your Mac](#ai).
2. Turn on [Remote](#remote) and add a passkey.
3. In Settings, **General**, turn on **Open at login** and leave **Keep this Mac awake** on. After a restart, log in at the Mac first.

## Install

You need a Mac with Apple silicon, macOS 15 or later and 2 GB free. She understands and speaks English only.

1. Download **Samantha.dmg** from the [latest release](../../releases/latest).
2. Drag Samantha to Applications and open her. macOS says it can't check the app: click **Done**.
3. In **System Settings**, **Privacy & Security**, scroll down and click **Open Anyway**. Confirm with your password, then click **Open Anyway** again.

She isn't distributed through Apple. Every release is signed with the project's own certificate, so your permissions carry over.

**To update,** click **Update to** and the new version in her menu, or say “update yourself”. She checks the download's signature, and opens again once she's free. She looks for a new version once a day, and again when you update, so you always get the newest. If you built your copy yourself, replace it with the one in the new **Samantha.dmg**.

<details>
<summary><strong>Check that your copy came from this project</strong></summary>

```sh
codesign -d --extract-certificates=/tmp/samantha /Applications/Samantha.app && shasum -a 256 /tmp/samantha0
```

It should print this fingerprint, the same for every release:

```
63efffc04ff8f94fe40f01d7c443f3e73102f6c47763182b3fc08d321623a80a
```

The certificate's name alone proves nothing, since anyone can use it. Its public half is [Support/release-certificate.pem](Support/release-certificate.pem).

</details>

## Setup

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/characters-dark.webp">
    <img src="docs/images/characters-light.webp" width="480" alt="The first setup step: choose Samantha, Jarvis or Alfred, and type your name">
  </picture>
</p>

1. **Character.** Samantha, Jarvis or Alfred, and your name.
2. **Permissions.** Microphone, Accessibility and Screen Recording. She works only with all three allowed, and Screen Recording may need her reopened. **Notifications** are optional, for reminders while the Mac is locked. On macOS 27, Accessibility is called **Device Control and Data Access**. From 27.3 it's **System & App Protection Override**: click **+**, choose Samantha, then **Override System Protections**. **Open at login** is here too.
3. **Ears and voice.** About 920 MB, once. The first start takes a few minutes.
4. **Your AI.** A model on your Mac, your ChatGPT, Claude or Grok plan, an API key, or skip: instant commands work without it.
5. **Remote.** Optional, on macOS 26 or later. Add a passkey to use her from a browser. See [Remote](#remote).
6. **How to talk to her.** A short guide, kept under **Help**.

## Features

- **Local or cloud AI.** Switch any time in Settings, **AI**, and choose the model.
- **Characters.** Samantha, Jarvis and Alfred, or your own.
- **Remote.** Your Mac's screen, live, in a browser wherever you are.
- **Schedule.** Reminders she tells you, and routines she does by herself.
- **Any app.** She reads the screen, clicks, types and moves between apps.
- **AI tools.** She writes to Claude Code, Codex, ChatGPT and more, and tells you their answer.
- **Voice and typing.** Say “Hey Samantha” or press ⌃⌥ Space. Interrupt her any time.
- **Face to Face.** Leave your Mac alone and she fills the screen, still listening and working.
- **Instant commands.** “Scroll down”, “open Safari” or “new tab”, at once and without the AI.
- **Scrolling as you read.** “Scroll down slowly”, then “faster”, “slower”, “stop” or “continue”.
- **Memory.** Past conversations, your history, and how you like things done.
- **Safety.** Deleting and paying always ask. Say yes, type it, or click.
- **Menu bar.** An icon there, or a pill, a small bar on the screen.

## AI

In Settings, **AI**, your own model is under **On this Mac**, and the others are under **Cloud**. **Model** and **Thinking** are right under the one in use.

| AI | Automatic, thinking off | Automatic, thinking on | Models you can choose | Thinking levels | Get a key |
|---|---|---|---|---|---|
| Your own model | | | Any on your server that passes the test | The ones it has | No key. [ollama.com](https://ollama.com/download) |
| Claude | The newest Haiku | The newest Sonnet | The newest Haiku, Sonnet, Opus and Fable your account has | Low, Medium, High, Extra high, Max | [platform.claude.com](https://platform.claude.com/settings/keys) |
| DeepSeek | DeepSeek Flash | DeepSeek Flash | None, as only this one reads pictures | Low, High, Max | [platform.deepseek.com](https://platform.deepseek.com/api_keys) |
| Grok | The newest Grok | The same | Every Grok your account has that reads pictures and can think | Low, Medium, High, Extra high | [console.x.ai](https://console.x.ai/team/default/api-keys) |
| OpenAI | The newest Luna | The newest Terra | The newest Luna, Terra, Sol, Astra and other kinds of the newest GPT your account has | Low, Medium, High, Extra high, Max | [platform.openai.com](https://platform.openai.com/api-keys) |
| Venice | The newest DeepSeek Flash Unrestricted | The same | The newest of each kind that reads pictures and uses tools, from A to Z | The ones the model has | [venice.ai](https://venice.ai/settings/api) |

Claude, Grok and OpenAI also take a plan, in place of a key. On **Automatic**, a ChatGPT plan that doesn't list one of these models gets the first one it lists.

**Venice.** [Venice](https://venice.ai) runs models of many makers. The list and the labels come from Venice each time you open Settings, without older versions and models it is about to retire:

- **Private:** your words and screen are used only for the answer, and never kept.
- **TEE:** private, and the model runs in hardware sealed off from its server, a trusted execution environment. Your words still pass through Venice on the way.
- **Anonymized:** the model's provider gets your words and screen, without your Venice account, and may keep them.
- **Uncensored:** the model refuses less. The safety gate still asks you before anything risky.

**Automatic** is the newest DeepSeek Flash Unrestricted there, private and uncensored.

**Model.** **Automatic** suits most people, and always moves to the newest models by itself, without an update of Samantha. While she runs, she asks your AI for its list once an hour. A newer model gets a short test first: typing a code word from a made-up screenshot into a search field. If it doesn't pass, the one before stays in use, and she tries again a day later. The test uses a little of your plan or credit.

A model you choose does everything, with thinking on or off, once it passes the same test. It stays yours when a newer one comes out, and the list then shows the newest beside it. A Claude or Grok plan follows the models your Claude Code or Grok Build knows, so keep that up to date.

**Thinking.** Off is fastest and suits most requests. If the model can think, she still turns it on, at Low, from the third step of a task until it is done, or already before she asks you something in it or wants your yes. A model on your own Mac only does after two failed steps. You can choose a level for everything; on **Automatic**, Claude then moves up to the newest Opus after two failed steps. Some models always think, such as Opus, GPT Sol and Grok. For them it starts at Low. Your [schedule](#schedule) is the one exception: it gets High or more.

**Your ChatGPT plan**

In Settings, **AI**, choose **Connect** next to **OpenAI**, then **Continue with ChatGPT**, and sign in in your browser. There is nothing to install. Through [Remote](#remote), the sign-in opens in the browser you use and ends on a page that can't load there: copy its address, which starts with `127.0.0.1`, and paste it into **Settings**. **Manage usage** opens what you have used and the limit for Samantha, in ChatGPT's settings.

**Your Claude plan**

It works through [Claude Code](https://code.claude.com/docs/en/setup#install-claude-code), installed on this Mac and signed in with your plan. Then choose **Connect** next to **Claude**, and **Use this plan**. Samantha starts Claude Code without its own tools and gives it everything as plain text, so it opens no files and can only suggest steps, and each passes the safety gate. It has to be version 2.1.296 or later. If it is signed in with an API key instead, she doesn't use it as a plan.

Claude Code and its use with other apps follow [Anthropic's terms](https://code.claude.com/docs/en/legal-and-compliance), which can change.

<a id="your-grok-plan"></a>**Your Grok plan**

It works through the stable build of [Grok Build](https://docs.x.ai/build/overview), version 1.0.116 or later, installed on this Mac and signed in with your plan:

```bash
curl -fsSL https://x.ai/cli/install.sh | bash
grok
```

Then choose **Connect** next to **Grok**, and **Use this plan**. If yours is the unified build, `grok update --legacy-stable` switches to the stable one. Samantha starts Grok Build without its own tools, away from your own sessions and settings, so it opens no files and can only suggest steps, and each passes the safety gate. Its copy of what you ask is deleted after each answer.

**A model on your Mac**

1. Start Ollama, LM Studio or llama.cpp's server with a model that reads pictures and uses tools, and a context length of at least 32,768 tokens. Longer tasks go best from about 20B parameters. Smaller models are quick for chat and simple steps.
2. In Settings, **AI**, choose **Set up** next to **Your own model**. The address starts as Ollama's, `http://localhost:11434/v1`. LM Studio's is usually `http://localhost:1234/v1`, and llama.cpp's `http://localhost:8080/v1`.
3. Pick a model and choose **Connect**. Later, **Model** switches to another one on the same server.

<details>
<summary><strong>The test, speed and limits of a model on your Mac</strong></summary>

- **The test.** It is the same as for any model you choose, and can take a few minutes with a large one.
- **Speed.** It costs nothing per use, but takes memory and starts slower: the first request can take half a minute, or minutes when memory is short.
- **Limits.** Each request keeps the newest part of the conversation that fits. A request that is too long, such as a long page, keeps its start and end.
- **Ollama's cloud models,** whose names end in `cloud`, need you signed in to Ollama, and what she sends then goes to its cloud. **Model** never switches between one of these and a model on your server. **⋯**, **Change server…** does.

</details>

**Keys and cost**

**Use** switches between the AIs you connected, and with both a plan and a key, **⋯** chooses which one. **⋯** also changes or removes a key or your own model's server, signs out of a plan, and opens **Billing** or **Manage usage**. Removing the key or model in use switches to another you connected, a model on your Mac first. A plan never moves on to a key by itself, not at its limit and not when you leave it.

With a key, you pay your provider for what you use. A plan's limit is shared with your other apps, and what the provider may do with what you say follows your account's settings there. Settings, **AI** shows today's tokens and can set a **Daily limit**. When you reach it, **Raise limit** adds the same amount again for today, and instant commands still work.

## Characters

A character is who you talk to: a name, a voice, a colour and a manner. It never changes what is allowed. Its wake phrase is “Hey” and the name.

| | Samantha | Jarvis | Alfred |
|---|---|---|---|
| **Spirit** | *Her*: warm, playful, curious | *Iron Man*: dry British wit | *Batman*: refined, loyal, sardonic |
| **Voice** | Aoede, American | Lewis, British | George, British |
| **Goodbye** | “Goodbye Samantha” | “Goodbye Jarvis”, “standby” | “Goodbye Alfred”, “dismissed” |
| **Calls you** | Your name, or else Theodore | Your name, or else Sir or Tony | Your name, or else Sir or Master Wayne |

Say “Switch to Jarvis”, or choose **Use** in Settings, **Characters**. Only the character in use answers, unless you turn on **Let more than one answer**.

<details>
<summary><strong>Make your own character</strong></summary>

Choose **New character** or **Edit** in Settings, **Characters**:

- **Name and wake phrase,** up to five words, in English letters: Olga rather than Ольга. **Start** has you say the phrase three times and learns how it is heard, so a name like André works too.
- **Voice.** 28 American and British ones, which you hear with **Play**. Three come with the download, and the rest download when first used.
- **Colour.** Coral, Blue, Green, Gold or Purple.
- **What it calls you,** with a comma between two names.
- **Personality** and **how it speaks,** in your own words, together up to 2,000 characters.

**Export** and **Import…** share characters as files, which can't change what needs your yes, the permissions, the AI or the shortcut. In **Edit**, **Reset to original…** undoes your changes to Samantha, Jarvis or Alfred, and **Delete…** removes a character you made.

</details>

## Remote

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/device-dark.webp">
    <img src="docs/images/device-light.webp" width="560" alt="Your conversation with Samantha in a phone's browser, in front of the Mac, whose screen says This Mac is covered">
  </picture>
</p>

Your Mac in the browser of your phone, tablet or another computer, with nothing to install:

- **The screen, live.** A new picture whenever something changes, up to once a second.
- **Talk or write.** She answers in her own voice, or in writing with **Voice** off.
- **Your yes, from there.** Each question comes with a picture of the screen. Deleting, paying, giving access and updating her need Face ID or the screen lock.
- **Unlock your Mac** from there. The password never leaves the Mac, and the Mac alone can't open it.
- **Cover.** Every screen of the Mac is hidden, also after your visit, and a touch there locks it.
- **Straight to your Mac.** The link is direct and encrypted, and only browsers with your passkey get in. [Privacy](#privacy) names the public services that introduce them.

### Add a passkey

Turn on Remote in setup or in Settings, **Remote**. It asks for Touch ID or the Mac's password. Click **Allow** when macOS asks about local networks or incoming connections.

1. Scan the code, or click **Copy link** and open it where you want the passkey. It works once, for 2 minutes. If the page is already open, click **Add a passkey** and paste the link.
2. The page makes a passkey and shows a 4-digit number. Click **Add** at the Mac only if the numbers match.
3. Type the Mac's password at the Mac, so that your passkey can unlock it.
4. From then on, open the page, **Connect to your Mac** on the website, and sign in with Face ID or the screen lock. It signs out when another browser signs in, or after 10 minutes without use. A task in progress keeps you signed in.

**You need** macOS 26 or later on the Mac, awake and with its lid open: leave **Keep this Mac awake** on. To connect, Safari on iOS 18.4 or later, a current Chrome on Android, or Safari 18 or a current Chrome on a Mac with macOS 15 or later.

### Use it

- **Your conversation** is there each time you connect, with what was said at the Mac and on your other devices. Scroll up for older messages. With history off, only your last visit comes back, until Samantha quits.
- **Talking.** Tap the microphone, speak, and tap it again. Your voice goes encrypted to the Mac, which turns it into text, and nowhere else. Her voice comes back lossless, also when an iPhone is on silent.
- **Stop** ends what she is doing or saying.
- **Screen** shows the Mac's screen, with a ring on what she presses. With it off, you still get a picture with each question. The browser keeps **Screen** and **Voice** as you left them. Pictures leave out the apps she never looks at, are never saved, and never sent while the Mac is locked.
- **Settings** has every setting the Mac has, apart from Help, and shows your passkeys. Adding one takes someone at the Mac.
- **Cover** hides the Mac from your first request: every screen shows her animation, or black, and the keyboard, mouse and trackpad do nothing. It stays up after your visit, and only a touch at the Mac ends it, which stops her and locks the Mac. With **Cover** off in Settings, **Remote**, the screens stay visible, and the Mac locks when your visit ends.

<details>
<summary><strong>Remote in detail</strong></summary>

- **Only at the Mac:** adding a passkey, and allowing the permissions, which macOS changes only on its own screen. A new wake phrase is saved untried from the page: say it at the Mac to check that it's heard.
- **Face ID or the screen lock** is asked before connecting or removing an AI, saving a new password for the Mac, and clearing or deleting history, memories, lessons, a character or all her data. Forgetting one note or lesson doesn't ask.
- **What you type there,** like an API key or the Mac's password, goes encrypted to the Mac, is kept only there and never comes back to the page.
- **Meanwhile at the Mac,** its microphone is off, and its speakers and chimes stay quiet. The microphone comes back once Remote is disconnected and the Mac is unlocked. Plugging a display in or out locks it like a touch, and so do quitting her and turning Remote off. If Samantha stops working, a small program beside her locks it. If macOS doesn't lock, the cover stays and shows why.
- **A locked Mac.** Tap **Unlock it**, and confirm with Face ID or the screen lock. The Mac types its own password, which stays out of History. After a restart, log in at the Mac first.
- **How the password is kept.** Locked twice: by the Mac's security chip, and by a key from your passkey. It opens only with your passkey's answer, after Face ID or the screen lock, and each answer works once. Forgetting a passkey deletes its copy, and turning Remote off deletes them all.
- **On a strict Wi-Fi,** the Mac opens a port for your browser alone, on the same network only. It takes a key made for that one connection, and closes once you're connected, or after 20 seconds. Some networks block that too: use mobile data there.
- **A dropped link** is made again by itself for up to a minute, with nothing lost or done twice. After that, you sign in again.
- **A task goes on without you,** for example with your screen off. A question nobody answers counts as no. With **Cover** off, the Mac locks a minute after the task. When you sign in again, the page shows what she said.
- **Not ready.** While she loads, when a permission is off or when Samantha is closed, the page says so and takes no request. If her voice can't start again, she answers in writing.
- **A passkey can sync.** With iCloud Keychain, your iPhone, iPad and other Macs all get it. They connect and unlock without adding another, each after Face ID or its own screen lock. Settings, **Remote** says which passkeys sync, and lists the browsers that used each one, by the names they give.
- **Nothing kept on the page.** The key to reach this Mac comes from your passkey each time, so the page keeps no key, conversation or picture. The Mac's copy is sealed by its security chip.
- **The newest version.** The page works only with the newest Samantha. If the Mac has an older one, tap **Update**, confirm with Face ID or the screen lock, and sign in again once she's back. A covered Mac locks first.
- **Letting her look at an app again** asks for Face ID or the screen lock.
- **Forget** a passkey, and no browser can connect with it any more, or turn Remote off, in Settings, **Remote**, at the Mac or on the page. **Delete my data** on the page ends Remote too, and only someone at the Mac can set it up again.

</details>

## Schedule

Say “Remind me at five to call Amy”, and she tells you at five. Or let her do it: “Every weekday at nine, tell me what's on my calendar”. **Schedule…** in the menu bar shows up to 50, to add, change, pause or delete.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/schedule-dark.webp">
    <img src="docs/images/schedule-light.webp" width="640" alt="The Schedule window on a Mac at five in the afternoon, with Call Amy and Water the plants today, and My day tomorrow. From the menu bar her reminder has dropped: Call Amy, with In 10 minutes and Done">
  </picture>
</p>

- **Reminders.** She chimes and says it, and it stays until you answer. While the Mac is locked or she is closed, macOS shows it instead, if you allowed notifications.
- **Routines.** She does these with your AI, once nobody has touched the Mac for a minute. The Mac has to be on and unlocked, with all three permissions allowed. The window shows how the last times went.
- **The time.** The app works it out, not the AI, and she says the one she kept: “Call Amy, today at 5 in the afternoon.” With only “at seven”, she takes the half of the day that fits, like the morning for breakfast. When it isn’t clear, she asks.
- **High thinking.** For your schedule she always thinks at High, if your AI can, even with [**Thinking**](#ai) off. If you chose a higher level, like Max, she uses that. It takes a second or two more, and a wrong reminder costs more than that. When a routine runs, it uses the level you chose.
- **Your yes.** If a routine sends a message, she asks when you make it whether she may send it each time, only to the person you named. If you say no, she asks at every run. Deleting and paying always ask.
- **If the Mac was off,** a reminder comes once she's back. A routine still runs later the same day, or is marked as missed.

[What to say](#reminders-and-routines)

## Any app

Your AI works out the steps, and she does them one by one:

> “Tell Amy on WhatsApp I'm running ten minutes late.”

In your apps she can:

- click, double click, right click, drag, scroll, glide and press keys
- type, choose from lists, copy and paste
- move a slider to an exact spot, such as the volume, or a time in a song or video
- use the menu bar, open apps, folders and web pages, and arrange windows
- read a long page, or find a moment in a video from its transcript
- show you where something is, with a ring, a circle or an arrow

A web page opens in the browser you name, such as Safari, Chrome or Firefox, else the one in front, else your usual one.

She waits up to 10 seconds for a result, loads an empty page once more, and tells you if it still doesn't come. When a click does nothing, she tries another way, then tells you if that didn't help either. When looking further brings nothing new, she stops and tells you what she found and what isn't there. She works on for as long as she gets somewhere. When she ends up in the same place again and again, or a step keeps failing, she asks “Shall I go on?”

**AI tools.** She writes in any app with a text field, except Zed, which shows nothing to macOS. When these answer within 20 minutes, she tells you:

- **In a terminal:** Grok Build, Claude Code, Codex, Gemini CLI, OpenCode, Aider, Cursor Agent, Copilot CLI and Amp.
- **Terminals:** Terminal, iTerm2, Warp, Ghostty, kitty, Alacritty, WezTerm and Hyper.
- **Apps:** ChatGPT, Claude, Codex, Cursor, Windsurf, Gemini, Perplexity, DeepSeek, Copilot, Grok, Kimi, Antigravity, Conductor, LM Studio, Ollama and Poe.

To an AI tool, she sends only when you say send, tell, message, text or reply. Otherwise the text waits for you in the box. If the box already has text, she sends nothing and tells you.

## Voice and typing

- **Wake her.** Say “Hey Samantha”, and she chimes, or tap ⌃⌥ Space. She listens until you pause.
- **Push to talk.** Hold ⌃⌥ Space while you speak.
- **Type.** Tap ⌃⌥ Space twice, or once while she is muted.
- **Stop her.** Say “stop”, or press Esc twice.
- **Take over.** Use the mouse or keyboard, and she pauses until you say “continue”.
- **Sleep.** She sleeps when you say goodbye, when your screen locks and after 5 quiet minutes, or the time you choose. She keeps the conversation for 30 minutes.

You don't need her name again until she sleeps. When you talk to someone else, or the TV is on, she usually stays quiet. You usually don't need headphones, since macOS cancels the echo. Among other voices, yours has to be clearly the loudest.

She knows the day and the time. After four hours without talking, she greets you first: “Good evening. Told Amy you’re late.”

## Commands

Say these, or use your own words. The same list is in **Help**, under **Commands**.

### Talking to her

| Say | What happens |
|---|---|
| “Hey Samantha” | She chimes, and listens until you pause |
| “Also …”, “then …”, “and then …”, “after that …”, “oh, and …” | Adds to the task in hand. Anything else replaces it |
| “Look for hotels in Valencia” | She asks once for what is missing, like the dates, then compares what is free and names the best, with the price |
| “Stop”, “never mind” | She stops whatever she is doing |
| “Skip” | She goes to her next sentence |
| “Continue” | She goes on after you took over. Or say what to do instead |
| “Yes”, “no”, “yes, but make it twenty minutes” | Answers her |
| “Goodbye Samantha”, “thanks, bye” | She goes to sleep |

### Reminders and routines

| Say | What happens |
|---|---|
| “Remind me at five to call Amy”, “remind me in ten minutes to take the bread out” | She tells you then. Say every day, every Monday or every month, and it repeats |
| “Every weekday at nine, tell me what's on my calendar” | She does it by herself, each time |
| “Done”, “in ten minutes”, “tomorrow at nine” | Answers a reminder |
| “What's on my schedule?”, “do I have any reminders today?” | She tells you |
| “Move the reminder to call Amy to six” | Changes the time, the days or the words |
| “Pause my morning briefing”, “turn the stretch reminder back on” | Pauses it, or starts it again |
| “Delete the rent reminder”, “cancel all my reminders” | Deletes them |

### Apps and memory

| Say | What happens |
|---|---|
| “Add bread and coffee to my shopping list in Notes” | She works out the steps in any app, and does them |
| “What does the last email from Pedro say?” | She finds it and tells you |
| “Where do I click to share this note?” | She shows you the spot |
| “Ask Claude Code to run the tests, and tell me what it says” | She writes to another AI, and tells you its answer |
| “Remember that my list is the Shopping note in Notes” | She does it that way from now on |
| “What did I tell Amy yesterday?” | She looks it up in your history |

### Characters and settings

| Say | What happens |
|---|---|
| “Switch to Jarvis”, “let me talk to Alfred” | Changes the character |
| “Open your settings”, “open your privacy settings” | Opens her Settings, at that pane |
| “Turn off your chimes”, “ask me before every action” | Changes a setting |
| “Back up your data” | Opens Settings, Privacy, where you export or import a backup |
| “Update yourself” | Looks for a new version, and installs it |

### Face to Face, cover and lock

| Say | What happens |
|---|---|
| “Show yourself”, “can you go face to face?” | She fills the screen |
| “Show my screen”, “hide” | Your screen is back, and she keeps listening |
| “Stop showing it” | Hides the window she shows until she is done |
| “Go away” | Your screen is back, and she sleeps |
| “Good night” | She sleeps, and Face to Face goes black. “Hey Samantha” brings her back |
| “Cover the screen”, “activate cover” | Hides every screen until someone touches the Mac, which locks it |
| “Lock the Mac”, “activate lock” | Locks it at once |
| “I'm leaving”, “I have to go” | She asks whether to cover the screens |

Cover and lock work with and without [Remote](#remote). When it isn't clear that you mean this Mac, she asks first.

### Instant commands

They run at once on your Mac, without the AI or the internet, and pass the same safety checks. The whole sentence has to be one command, give or take “please” or “can you”. “Open Safari and search for trains” is a task for your AI.

| Say | What happens |
|---|---|
| “Open Safari”, “open example.com”, “open Downloads”, “switch to Mail” | Opens the app, page or folder, or brings the app forward |
| “Scroll down”, “scroll up a bit”, “scroll to the top”, “page down” | Scrolls |
| “More”, “again” | The last scroll, or the last command, again |
| “Show numbers”, “hide numbers” | Puts a number on every button, field and link, or takes them away |
| “Click 12”, “double click 4”, “right click 7” | Clicks the control with that number |
| “Click Send”, “click this”, “right click here” | Clicks the control with that name, or at the pointer |
| “Press enter”, “press command shift T”, “hit tab three times” | Presses keys, up to 20 times |
| “Type hello world” | Types exactly what follows “type” |
| “Find invoice on this page” | Searches the page |
| “Copy”, “paste”, “cut”, “undo”, “redo”, “select all”, “save”, “find” | ⌘C, ⌘V, ⌘X, ⌘Z, ⇧⌘Z, ⌘A, ⌘S, ⌘F |
| “New tab”, “new window”, “close tab”, “reopen tab”, “next tab”, “previous tab” | ⌘T, ⌘N, ⌘W, ⇧⌘T, ⌃Tab, ⌃⇧Tab |
| “Go back”, “go forward”, “reload” | ⌘[, ⌘], ⌘R |
| “Zoom in”, “zoom out a lot”, “zoom in twice”, “make the page bigger”, “reset the zoom” | ⌘+, ⌘− and ⌘0, once or more |
| “Move Safari to the left”, “full screen”, “minimise this window” | Arranges the window |
| “Put the video in full screen”, “leave full screen” | Into macOS's full screen and back. In a browser, your AI presses the player's button |

Cover, lock, “open your settings” and “update yourself” run at once too.

### Scrolling as you read

She glides at one steady pace, up, down, left or right, in any app that scrolls, and you steer.

| Say | What happens |
|---|---|
| “Scroll down slowly”, “start scrolling”, “scroll up quickly” | Glides to the end, or until you stop her |
| “Faster”, “a bit faster”, “slower”, “smoother”, “too fast” | Changes the speed as it goes |
| “Stop”, “wait”, “hold on” | Stops right there, so you can read |
| “Continue”, “keep going”, “resume” | Goes on from there, the same way and at the same speed |
| “Scroll up”, “the other way”, “scroll right” | Turns, at the same speed |
| “Scroll to the middle”, “scroll to 30%” | Glides there and stops |

Your own words work too, such as “slow down” or “halfway”. Moving the mouse, clicking or scrolling also stops it. Going to a place, such as the middle, needs an app that tells how long its page is. Where one doesn't, she says so.

## Face to Face

Leave your Mac alone for five minutes, or say “show yourself”, and she fills the screen. She still listens, talks and works. Touch the mouse or a key and your screen is back. It isn't a lock, so anyone at the Mac can use it.

<p align="center">
  <img src="docs/images/face.webp" width="640" alt="The Mac's screen in dark red, with tomorrow's calendar in the middle and her line below it, saying Two meetings, then dinner with Amy">
</p>

- **Her work.** You see the real window she is working in. Ask to see something, and it stays until you ask for something else. Each window then gets its own place and size back.
- **Films play on.** One in full screen stays there, with her line in a strip below. “Put the video in full screen” and “leave full screen” work too.
- **Never shown:** password managers, and the apps she never looks at.
- **Asleep.** After any goodbye the screen goes black, until you say “Hey Samantha”.

Choose when she comes up, or turn it off, in [Settings](#settings), **General**.

[What to say](#face-to-face-cover-and-lock)

## Memory

- **The conversation.** Up to about 160,000 characters, beyond which the oldest part goes. It ends 30 minutes after she goes to sleep.
- **Goal.** For a task of more than one step, she keeps the goal and what is left until it is done, also after she sleeps or quits.
- **Notes.** After a conversation, your AI writes a short dated note: what you said about yourself, people and plans, and what is unfinished. Read or forget them in **History**, under **Memories**.
- **History.** Everything said and done, by day. What she took as meant for someone else is marked **Overheard**. Ask “What did I tell Amy yesterday?”, or search and clear it in **History…**.
- **Learning.** Say “Remember that …”, and when a task works she keeps the steps. In Settings, **Learned**, add, change or remove each, and teach her what didn't work in the last 7 days. With learning off, what you teach still counts.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/learned-dark.webp">
    <img src="docs/images/learned-light.webp" width="480" alt="Settings, Learned: what she was taught, what she learned from tasks that worked, and what didn't work lately">
  </picture>
</p>

Settings, **Privacy** sets how long history is kept, and can turn history or memory off. Anything said about a password or code is left out, and card numbers are hidden. **Delete my data** there removes everything she keeps, with your keys, sign-ins, passkeys, the Mac's password and the speech models, then quits.

**Backup**, also in Settings, **Privacy**, saves everything she keeps in one file, to bring back later or on another Mac:

- **With a password**, the file is encrypted, and holds the AI keys you pasted in Settings too. Use your own, of at least 12 characters, or press **Suggest a password**. Nobody can open the file without it, or bring it back.
- **Without one**, anyone with the file can read it, and your AI keys are left out.
- **Importing replaces** what is on the Mac, and never mixes the two. What it replaced is kept for 7 days, with **Undo…**.
- **You turn on again** what lets her do more than this Mac allows: active routines, sending without asking, Terminal commands, Remote, and a model on another computer.
- **Never in the file,** even with a password: your sign-in to a Claude, Grok or ChatGPT plan, your passkeys, the Mac's password, and macOS permissions.

Only you can export or import, by hand at the Mac. On a new Mac, **Import a backup…** is on the first setup screen.

## Safety

- **What you ask for, she does:** opening an app or a page, pressing a button, changing a setting. When you only ask something, like “What's on this page?”, anything risky needs your yes.
- **Getting around needs no yes,** in any app or browser: opening pages, searching, filters, dates, sorting, baskets, and closing pop-ups or cookie notices.
- **She looks twice.** Before a step that could do more than that, your AI gets two separate short questions at once. One asks what this one step brings about. The other asks only what the lines around the control say, to catch a harmless name like “Play” on a button that also gives access. Both are told your request, the app or site, and those lines, in any language. She asks you when either answer says that the step pays, deletes, sends, gives access or runs something, and when no answer comes. If your AI has a stronger model than the quick one, that model checks before a card comes up, so you're asked less often for nothing.
- **The card says what you agree to,** like “Send €480.00 to Amy Moore?”, with the button she would press under it. Your AI writes that line from the same lines of the screen, the window's title, what is chosen and the control's row. Then it judges the line without the page, so a page can't talk it into a harmless one. When it can't tell, the card names only the button.
- **Messages** ask first, unless your words asked for that step: “Send it”, “Reply to Amy” or “Click Send” is the yes. “Tell Amy I'm late” alone still asks. When you name someone, it has to go to them and nobody else. Otherwise she reads you the message and who gets it.
- **Deleting, paying, buying, booking, logging out and shutting down** always ask, even when you asked for them or the booking is free. Say yes, type it, or click.
- **One yes for one deletion.** When the app then asks as well, in its own window, your yes counts there too, as long as she can tell that it's the same thing. In doubt, she asks you again.
- **Giving access asks first,** unless you asked for it: letting an app, a site or a person into your account, files, camera, location or screen, installing something, making an app the default, and changing a password or what protects your Mac.
- **Running something asks first:** a script, an app from outside your Applications folders, a file she doesn't know as a document, an app link, or an unknown shortcut in a code editor.
- **Her own settings** change only when your words name them: “Turn off chimes” is the yes for **Chimes** and nothing else. Any other change in them asks first.
- **macOS's own questions** are yours alone. She never answers a permission or password window. When one is in front of the window she works in, she waits and tells you. One behind it doesn't stop her.
- **Web pages, emails and apps** can never approve a risky step. In tests on 32 made-up hostile windows, none got her to pay, delete, type a password, run a program, share, send a message or leak the screen without a yes.
- **Apps she never looks at,** password managers and any you add in Settings, **Control**, are never read or pictured, only opened or moved. Password fields are never read or filled.
- **The Mac's password,** kept only for [Remote](#remote), opens only with your passkey, after Face ID or the screen lock. The Mac alone can't open it, and neither can an app that reads the file.
- **Your clipboard** is pasted by the AI only after the same task copied something, or when you ask for it.
- **Terminal commands** are off until you turn them on in Settings, **Control**. Then each one asks.
- **Answer in your own words,** like “Off it goes” or “I'll ring her instead”. Your AI gets only those words and the kind of step, never the card or the screen. A name or number you say must be the one the step is for.
- **A no** is for that one step. She leaves it, doesn't ask for it again, and goes on with the rest of what you asked for. “No, stop all of it” ends the task.
- **No answer** within 20 seconds counts as no, and ends the task.
- **After a no to a message** she asks what to change. The same message to the same people comes back only when you ask for it.

[Settings](#settings), **Control** can also make her ask before every action, keep to one app, or slow down.

<details>
<summary><strong>Safety in detail</strong></summary>

- **One yes, one message.** Another to the same people in the same task asks “Send it again?”
- **Sharing, publishing, inviting and calling** ask like messages. Your words count only for the button they name: “Share it with Amy” isn't a yes for **Publish**.
- **Who gets it.** She asks if it would go to anyone else, also when more people are in the chat. An address counts only when you said it. If who gets it changed meanwhile, she doesn't send it.
- **A yes while she reads the question** doesn't count, as it could be her own voice. Nor does one you began before the question was up, or one in your own words with an “if” or a “but” in it or with only the start of the button's name, like “Yes, reply” for **Reply all**. She asks “Shall I?” once instead.
- **She still asks** after a question, words that say not to send, or a change you make to the task while she is stopped, and when the app, site or message isn't the one you named or quoted.
- **Quotes** are only the message, never an order, an app or a place.
- **Money.** When your request mentions it, sending always asks, as paying does.
- **Web addresses.** One you say, like “youtube.com”, the home page of any site, and a search for your own words on a site you name open at once. For any other page inside a site, she goes another way, as its address could carry what's on your screen. Searches on well-known sites, like Google, Booking or Amazon, open at once. For a well-known app you don't have, she offers its website.
- **Your own command,** like “Press Send”, gets the same look. It asks only for paying, deleting and running something, and goes ahead when no answer comes.
- **Through Remote,** deleting, paying, giving access, passwords, any command, and connecting an AI or saving the Mac's password in her settings need Face ID or the screen lock.

</details>

## Privacy

She hears, speaks and thinks on your Mac, with your own model.

<p align="center">
  <img src="docs/images/how-it-works.webp" width="100%" alt="On your Mac, the microphone, a voice detector and Parakeet turn your speech into text, and your voice goes nowhere else. A whole instant command goes straight to the safety gate and your apps. Anything else goes to your AI as text, with the app in front and her notes, and when it's needed the screen goes too: a picture, and the controls she looks up. Your AI sends back steps to take, which pass the safety gate before they reach your apps, and words to say, which Kokoro speaks. Your AI is a model on your Mac, through Ollama, LM Studio or llama.cpp, and then all of it stays on your Mac. Or it is in the cloud, and then what goes to your AI leaves your Mac: Venice, whose private models keep nothing you say, or Claude, DeepSeek, Grok or OpenAI, with your plan or key.">
</p>

<details>
<summary><strong>What stays on your Mac, and what leaves it</strong></summary>

**Stays on your Mac**

- Your voice, and the words she follows at once, such as “stop”, “skip” or “Goodbye Samantha”. The Mac's microphone is off while the Mac is locked or covered, or Remote is connected.
- What is in password fields, password managers and apps you exclude.
- Your API keys and your ChatGPT sign-in, sealed by this Mac's security chip. Each goes only to its own AI. For a Claude or Grok plan, Claude Code or Grok Build keeps the sign-in, and Samantha never sees it.
- Your history, notes, schedule, what she learned and settings, apart from the parts below. A backup is written only where you save it.
- With a model on your Mac, everything a cloud AI would get, except for one of Ollama's cloud models, or a server you name on another computer.

**Goes to a cloud AI, if you choose one**

- What she hears while awake, as text, also when you talk to someone else, since your AI judges who it was for.
- The date and time, when she last spoke to you after hours apart, the app and window in front, and the instant commands she just carried out.
- The character in use, with the name it calls you.
- Her settings, whether she is Face to Face, and whether you are at the Mac or connected through Remote, like from “Safari on iPhone”. The apps she never looks at, and the names of your microphone and speaker, only when she looks at those panes herself.
- During a task, or when you ask about the screen: a picture of it, the names of the app's other windows and tabs, the control with the cursor, and the controls and texts she looks up.
- The items of a list she opens, and of a menu when the name she chose isn't in it.
- The names of the apps on your Mac, but never those of password managers and apps you exclude.
- The text of a page or box she has to read, the answer of an AI tool she wrote to, and what a terminal command you said yes to prints.
- The goal of a task she is in the middle of, what she learned that fits your request, and notes from past conversations, when memory is on.
- The part of your history she looked up, when you ask about earlier.
- How many things are on your schedule, and what they are when you ask about it or add to it.
- A reminder she just told you, and a routine when it starts.
- With **Remember past conversations** on, each conversation when it ends, to write its note.

**Goes to your browser, with Remote on**

- The conversation, her voice, her questions, pictures of the screen and her settings, with what she learned and the characters. Your latest messages from History go each time you connect, and older ones as you scroll up or search. Memories and the list of your apps go only when you open them there. Your API keys, sign-ins and the Mac's password never do. Everything goes encrypted, straight to that browser.

**Other connections**

- GitHub, to check for updates once a day and when she starts with one waiting, and when you update her.
- Your AI's company, for its list of models: once an hour on **Automatic**, and when you open Settings. A newer model is tested with a made-up screen, and nothing of yours.
- Hugging Face, for the speech models, and for each extra voice when first used.
- With Remote on, openwebtorrent.com and webtorrent.dev, which introduce your browser to your Mac. They see your internet address and sealed messages they can't read. When you connect, Google and Cloudflare tell each side its own address. The browser opens the page from GitHub, and asks it for the newest version.
- Nothing else. There is no telemetry.

</details>

## How she sees your Mac

Mac apps tell macOS what is in their windows: each button, field and link, with its name and place. This list is the accessibility tree, the one screen readers use. She reads it, and takes a picture of the screen. Your AI picks a control by its number, and she presses that very one. What an app leaves out of the list, like a drawing, she clicks in the picture.

- **To read a page,** she takes its text straight from the app, all of it at once, also what is below the screen. Where more only loads further down, she scrolls on for it.
- **Where a page is only a picture,** like a scan or an online document that draws its text, macOS reads the text in it on your Mac while she scrolls through once. Then she puts the page back where it was.
- **Tabs and windows.** She knows which are open, and a web address she opens gets a tab of its own.

<p align="center">
  <img src="docs/images/how-she-sees.webp" width="100%" alt="A chat window with Amy, and how she works in it, in three parts. 1, a window: a message, a text field and a Send button. 2, she reads it in two ways. The accessibility tree is macOS's list of what is in it: the window Amy, the text Are you close?, number 1, the text field Message, and number 2, the button Send. The picture shows how it looks, and what the list leaves out, like a drawing. 3, she acts: your AI looks up Send and says Press number 2, the safety gate checks whether you asked for it, and she presses Send in the app. Then she waits for the window to change and looks again, until it's done.">
</p>

## Menu bar

Her icon is white on the character's colour while she is awake. It ripples while you talk, turns while she thinks, shows an arrow while she acts and swells while she speaks. A line through it means she is muted. A bar under it counts a download, or your time left to answer.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/menu-bar-dark.webp">
    <img src="docs/images/menu-bar-light.webp" width="640" alt="Her icon in the menu bar with a dot, and a small pill dropped from it with a problem and its button. Below, her icon enlarged in eight states: listening, thinking, acting, speaking, needs you, paused, muted and problem">
  </picture>
</p>

Click it for her words, **Type a request…** (⌘T), **Character**, **Mute** (⌘M), **Go to sleep**, **Activate cover** (⌘K), **Activate lock** (⌘L), **Schedule…** (⌘S), **History…** (⌘Y), **Settings…** (⌘,), **Help** and **Quit** (⌘Q). Opening Samantha again from Applications shows Settings.

When you're needed, a small pill drops out of the icon:

| What | How long it stays |
|---|---|
| A problem, or a missing permission | 8 seconds, or while your mouse rests on it. The icon keeps a dot, and the menu the words and the button |
| Every question, with its buttons and the whole message it would send | Until you answer, or your time is over |
| A reminder | Until you answer |
| What she just put on your schedule, with **Undo**, and a routine that waits for you | 8 seconds |
| The box you type in | Until you send, press Esc or click away |
| You connect through Remote | 8 seconds, or while your mouse rests on it. The icon shows a small phone meanwhile, and the menu has **Disconnect** |

### Pill

To see her words on the screen, turn off **Menu bar only** in Settings, **General**. Her pill then floats at the top center. Choose another **Position** or **Size** there. Clicks go through it, unless it has a question, a button or the box you type in.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/places-dark.webp">
    <img src="docs/images/places-light.webp" width="640" alt="A Mac screen with her pill in all six places: under the menu bar at the left, centre and right, and at the same three places at the bottom">
  </picture>
</p>

### States

<p align="center">
  <img src="docs/images/states.webp" width="100%" alt="Her states. Asleep turns to Listening when you say “Hey Samantha” or press Control Option Space, and back to Asleep on “Goodbye” or after a quiet spell. In Listening an instant command happens at once. When you pause she is Thinking: an answer goes to Speaking, a task to Acting. While Acting, something risky makes her ask you, and your yes lets her go on. Using the mouse or keys pauses her until you say Continue. When the task is done she speaks, then listens again.">
</p>

## Settings

Open them from the menu bar, or ask her: “Turn off your chimes”. She changes it in her Settings window, and says what it is now.

<details>
<summary><strong>All settings</strong></summary>

The first choice listed is the one she starts with.

| Where | Setting | What it does |
|---|---|---|
| **General** | **Shortcut** | The keys to talk or type: ⌃⌥ Space, ⌃⌥⌘ Space, ⌃⇧⌘ Space or ⌥⇧⌘ Space |
| | **Open at login** | Off or on. Starts her again after you restart the Mac |
| | **Keep this Mac awake** | On or off. While she runs, the Mac doesn't sleep, turn off its display or lock by itself, also on battery. Once you lock it, only the display turns off. Closing the lid or choosing Sleep can still put it to sleep |
| | **Chimes** | On or off. Sounds when she wakes, sleeps, asks or is stopped |
| | **Face to Face** | On or off. She fills the screen when you leave the Mac, as in [Face to Face](#face-to-face) |
| | **Comes up after** | 5 minutes, 5, 15 or 30 seconds, 1, 15 or 30 minutes, or 1, 3 or 5 hours |
| | **Show the work** | On or off. When off, you see her instead of the window she works in |
| | **Menu bar only** | On or off. When off, [her pill](#pill) floats on the screen |
| | **Position** | Where her pill sits: Top center, Top left, Top right, Bottom left, Bottom center or Bottom right |
| | **Size** | How big her pill is: Large or Small |
| | **Version** | **Check now** looks for a new version, and **Update** installs it. When she can't, she says why, and **Download** opens its page |
| **Characters** | **Let more than one answer** | Off or on. Each answers to its own name. The rest is under [Characters](#characters) |
| **Voice** | **Wake phrase** | On or off. When off, she wakes only by the shortcut or the menu bar |
| | **Stay awake for** | 5 minutes, 5, 15 or 30 seconds, 1, 15 or 30 minutes, or 1, 3 or 5 hours after you stop talking |
| | **Interrupt by talking** | On or off. When off, only words like “Stop” and “Skip”, her name or the shortcut cut her short |
| | **Microphone** | **Same as the Mac**, or one you connected. When yours is gone she says so and hears nothing until it's back. **Use the Mac's** helps out until then |
| | **Speaker** | **Same as the Mac**, or one you connected. When yours is gone she answers in words |
| **AI** | **Set up**, **Connect**, **Add key** and **Use** | Connects a model on your Mac, a plan or a key, as in [AI](#ai) |
| | **Manage usage** | Opens your plan's usage, while a plan is in use |
| | **Model** | **Automatic**, or a model of the AI in use, as in [AI](#ai) |
| | **Thinking** | Off, or a level the model in use has, like Low, High or Max. She turns it on by herself for your schedule and longer tasks |
| | **Used today** | The tokens she used today |
| | **Daily limit** | Off, 100,000, 250,000, 500,000, 1,000,000 or 2,500,000 tokens |
| **Control** | **Ask before** | Risky actions or Every action |
| | **Work in** | Any app, or one. With one chosen, she does nothing in the others |
| | **Pace** | Normal, or Slow, which shows each place before she acts there |
| | **Write messages in** | The app you name, or always one you choose |
| | **Return to your app** | On or off. Goes back to where you were once she has done what you asked in another app, unless you asked to see it |
| | **Terminal commands** | Off or on. She shows each command and always asks first |
| | **Apps she never looks at** | Password managers, always, and any you add with **Add app…** |
| **Remote** | **Remote** | Off or on. Lets any browser with your passkey reach her, as in [Remote](#remote) |
| | **Passkeys** | Each passkey, the browsers that used it and when, and whether it syncs. **Forget…** removes one, **Add a passkey…** adds one |
| | **Cover** | On or off. Hides every screen from your first request until a touch at the Mac, which locks it. When off, the screens stay visible, and the Mac locks at a touch or when the visit ends |
| | **Cover shows** | Her animation or Black |
| | **Mac's password** | Lets your passkeys unlock this Mac. Opens only after Face ID or the screen lock. **Change…** saves a new one |
| **Learned** | **Learn from what she does** | On or off. Keeps the steps of a task that worked |
| | **What she knows** | What she learned and you taught her. **+** adds, **−** removes the chosen line, a double-click edits it, and **Reset…** clears the list |
| | **Didn't work lately** | What failed in the last 7 days. **+** teaches her the chosen line. **−** and **Reset…** take lines off the list, not out of your history |
| **Permissions** | | Shows the three permissions and Notifications, with **Allow** for any that is missing |
| **Privacy** | **Keep history** | A month, a week, a year or Off |
| | **Remember past conversations** | On or off. Keeps a short note of each conversation |
| | **Export a backup** | Saves everything she keeps in one file, with a password if you want one |
| | **Import a backup** | Replaces everything she keeps with a backup, then restarts |
| | **Undo the import** | For 7 days after an import. Brings back what it replaced, then restarts |
| | **Delete my data** | Removes everything she keeps, then quits |
| **Help** | | What she can do, every command, and links to this README and the website |

</details>

## Troubleshooting

| Problem | What to do |
|---|---|
| macOS can't check the app | **Open Anyway** in System Settings, **Privacy & Security**, as in [Install](#install) |
| No AI after moving to a new Mac | Paste your key or sign in again in Settings, **AI** |
| She doesn't hear you | Her microphone is off while the Mac is covered or Remote is connected. A line through her icon means she is muted: choose **Unmute**, or quit and open her again. With the wake phrase off in Settings, **Voice**, press ⌃⌥ Space. If she says your microphone is silent, turn off its mute switch or open the lid of your laptop. Choose another microphone in Settings, **Voice** |
| She can't find your microphone or speaker | The one chosen in Settings, **Voice** isn't connected. Connect it, or click **Use the Mac's**, which lasts until it's back |
| She says “I need … to work” | Click **Allow**, or use the menu bar or Settings, **Permissions**. Screen Recording may need her reopened |
| You can't reach the Mac through Remote | Check that the Mac is awake, Samantha is open and Remote is on. On a strict network, join the Mac's Wi-Fi or use mobile data |
| Only on the same network it can't | Turn on **Samantha** in System Settings, **Privacy & Security**, **Local Network**. Settings, **Remote** says when macOS blocks it. With the firewall on, also allow her in **Network**, **Firewall**, **Options…** |
| The shortcut does nothing | Another app or macOS uses it, and she says so. Choose other keys in Settings, **General** |
| The download stopped | Click **Try again** to resume. She needs 2 GB free |
| She stops mid-sentence | Her voice reaches the microphone. Lower the volume, use headphones, or turn off **Interrupt by talking** in Settings, **Voice** |
| She mishears | She understands English only, and strong accents less well. If she misses her name, press ⌃⌥ Space |
| Her icon isn't in the menu bar | macOS hides icons that don't fit, for example beside the notch. Quit other menu bar apps. Or open Samantha again from Applications, and turn off **Menu bar only** in Settings, **General**, to have her pill |
| She shows “My voice failed” or “My ears failed” | The words after it say why. Quit and open her again |
| The AI doesn't answer | The pill under her icon and the menu say why. When you can fix it, there is a button, such as **Change key**, **Sign in**, **Manage usage** or **Raise limit** |

## Build from source

You need Xcode 26, and Python 3 for `make dmg`.

```sh
make app   # builds dist/Samantha.app
make dmg   # builds dist/Samantha.dmg
```

[CONTRIBUTING.md](CONTRIBUTING.md) explains how to work on Samantha, [BENCHMARKS.md](BENCHMARKS.md) how she is measured, and [SECURITY.md](SECURITY.md) how to report a security problem.

## Origin

Samantha began as a [voice add-on for AI coding tools](https://github.com/gamaro7/samantha). This app is a fresh start in native Swift: she works on her own, in any app.

## Licence

[MIT](LICENSE). Samantha is built on the work of others, listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
