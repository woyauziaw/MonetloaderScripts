# Autotranslate.lua

A real-time, non-blocking translation script integrated with MoonImGui (`mimgui`) for SA-MP Android. It automatically intercepts incoming chat messages and offers commands to output outgoing messages in various tones (Formal, Casual, Gangster/AAVE Slang).

---

## Core Features

* **Universal Chat Interceptor:** Supports automatic detection and translation for regular chat, Walkie-Talkie (`/wt`), low/whisper (`/l`), shout (`/s`), and roleplay actions (`/me`, `/do`).
* **Non-Blocking Architecture:** Built using `copas` asynchronous HTTP requests to prevent game freezing during API execution.
* **Outgoing Tone Presets:** Commands to translate input text and send directly into game chat in formal, casual, or hood/gangster slang.
* **Sub-Command Support:** Option to prefix outgoing translations with native server commands (e.g., `/trg /wt [text]`, `/trf /s [text]`).
* **Interactive ImGui Menu:** Includes toggle switches, customizable target language settings, quick translation tools, and command references.
* **Persistent Configuration:** Auto-saves user settings to `AutoTranslate.ini`.

---

## Commands Reference

| Command | Usage | Description |
| :--- | :--- | :--- |
| `/trmenu` | `/trmenu` | Opens the ImGui configuration menu. |
| `/autotr` | `/autotr` | Toggles incoming chat auto-translation ON/OFF. |
| `/tri` | `/tri [text]` | Translates input text into Indonesian (Chatbox view). |
| `/trf` | `/trf [/cmd] [text]` | Translates input text into Formal English and sends to chat. |
| `/trc` | `/trc [/cmd] [text]` | Translates input text into Casual English and sends to chat. |
| `/trg` | `/trg [/cmd] [text]` | Translates input text into Gangster/AAVE Slang and sends to chat. |

---

## Sub-Command Examples

```text
/trg /wt hey bro where are you?      --> Sends slang translation to Walkie-Talkie channel
/trf /s don't move!                  --> Sends formal translation to Shout channel
/trc /l keep it down bro             --> Sends casual translation to Whisper channel
/trf /me takes wallet from pocket    --> Sends formal translation to Roleplay Action channel

Back to Main Repository

