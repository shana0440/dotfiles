import QtQuick
import "../Services" as Services

QtObject {
    id: root

    readonly property var inputItem: Services.InputMethod.inputItem
    readonly property bool available: Services.InputMethod.available
    readonly property var states: ({
        "input-keyboard-symbolic": ["EN", "English"],
        "input-keyboard": ["EN", "English"],
        "fcitx_mozc": ["日", "Japanese"],
        "fcitx_mozc_hiragana": ["あ", "Japanese · Hiragana"],
        "fcitx_mozc_katakana_full": ["ア", "Japanese · Katakana"],
        "fcitx_mozc_katakana_half": ["ｱ", "Japanese · Half-width Katakana"],
        "fcitx_mozc_alpha_full": ["Ａ", "Japanese · Full-width Latin"],
        "fcitx_mozc_alpha_half": ["A", "Japanese · Latin"],
        "fcitx_mozc_direct": ["A", "Japanese · Direct input"],
        "fcitx-chewing": ["注音", "Traditional Chinese · Zhuyin"]
    })
    readonly property var stateInfo: states[Services.InputMethod.icon] ?? null
    readonly property string label: !available ? "IM?" : stateInfo?.[0] ?? "IM"
    readonly property string description: !available ? "Fcitx5 unavailable" : stateInfo?.[1] ?? "Input method"
}
