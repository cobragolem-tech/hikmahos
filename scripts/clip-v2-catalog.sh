#!/usr/bin/env bash
set -euo pipefail

V2_DIR="$HOME/hikmah-v2"
SRC_CLIP="$V2_DIR/src/hikmah-clipboard"
[ -d "$SRC_CLIP" ] || { echo "[ERROR] $SRC_CLIP directory nahi mila!"; exit 1; }

# 1. Generate hc_catalog.h (Offline Unicode Catalog: 9 Emoji, 7 Kaomoji, 7 Windows Symbol Categories)
python3 - "$SRC_CLIP/hc_catalog.h" << 'PY_GEN_CAT'
import sys

def c_str(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'

EMOJIS = [
    # 1: Smileys & Emotion
    (1, "😀", "grinning smile happy"), (1, "😃", "smiley happy joy"), (1, "😄", "smile laugh happy"),
    (1, "😁", "beam grin teeth"), (1, "😆", "laughing haha xd"), (1, "😅", "sweat smile relief"),
    (1, "🤣", "rofl laugh lol"), (1, "😂", "joy tears laugh lol"), (1, "🙂", "slightly smiling"),
    (1, "🙃", "upside down silly"), (1, "😉", "wink"), (1, "😊", "blush warm smile"),
    (1, "😇", "angel innocent halo"), (1, "🥰", "hearts love smiling"), (1, "😍", "heart eyes love"),
    (1, "🤩", "star struck wow"), (1, "😘", "kiss blow heart"), (1, "😋", "yum delicious"),
    (1, "😜", "wink tongue crazy"), (1, "🤪", "zany goofy"), (1, "🤑", "money mouth rich"),
    (1, "🤗", "hug embrace"), (1, "🤭", "oops giggle"), (1, "🤫", "shush quiet secret"),
    (1, "🤔", "thinking hmm"), (1, "🫡", "salute respect"), (1, "🤐", "zipper quiet"),
    (1, "🤨", "raised eyebrow sus"), (1, "😐", "neutral poker face"), (1, "😑", "expressionless poker"),
    (1, "😶", "silent no mouth"), (1, "😏", "smirk smug"), (1, "😒", "unamused annoyed"),
    (1, "🙄", "eye roll"), (1, "😬", "grimace awkward"), (1, "😌", "relieved calm peace"),
    (1, "😔", "pensive sad"), (1, "😪", "sleepy tired"), (1, "😴", "sleeping zzz nap"),
    (1, "😷", "mask sick"), (1, "🤒", "fever sick"), (1, "🤕", "bandage hurt"),
    (1, "🤢", "nauseated sick"), (1, "🤮", "vomit sick"), (1, "🤧", "sneeze cold"),
    (1, "🥵", "hot heat"), (1, "🥶", "cold freezing"), (1, "😵", "dizzy"),
    (1, "🤯", "mind blown"), (1, "🤠", "cowboy"), (1, "🥳", "party celebrate"),
    (1, "😎", "cool sunglasses"), (1, "🤓", "nerd glasses study"), (1, "🧐", "monocle inspect"),
    (1, "😕", "confused"), (1, "😟", "worried"), (1, "😮", "surprised open"),
    (1, "😲", "astonished shocked"), (1, "😳", "flushed"), (1, "🥺", "pleading please"),
    (1, "🥹", "holding tears touched"), (1, "😨", "fearful scared"), (1, "😰", "anxious sweat"),
    (1, "😢", "cry tear sad"), (1, "😭", "loudly crying sob"), (1, "😱", "scream horror"),
    (1, "😞", "disappointed sad"), (1, "😩", "weary tired"), (1, "😤", "triumph steam"),
    (1, "😡", "angry mad red"), (1, "😠", "angry mad"), (1, "🤬", "cursing furious"),
    (1, "💀", "skull dead bruh"), (1, "☠️", "skull danger"), (1, "🤡", "clown joke"),
    (1, "👻", "ghost spooky"), (1, "👽", "alien ufo"), (1, "🤖", "robot ai bot"),
    (1, "❤️", "red heart love"), (1, "🧡", "orange heart"), (1, "💛", "yellow heart"),
    (1, "💚", "green heart"), (1, "💙", "blue heart"), (1, "💜", "purple heart"),
    (1, "🖤", "black heart dark"), (1, "🤍", "white heart pure"), (1, "🤎", "brown heart"),
    (1, "💔", "broken heart sad"), (1, "❤️‍🔥", "heart fire passion"), (1, "💕", "two hearts love"),
    (1, "💖", "sparkling heart"), (1, "💯", "100 hundred perfect"), (1, "💥", "boom explosion"),
    (1, "💫", "dizzy star"), (1, "💬", "speech chat"), (1, "💭", "thought bubble"),
    # 2: People & Body
    (2, "👋", "wave hello hi bye"), (2, "🤚", "hand stop"), (2, "✋", "raised hand five"),
    (2, "👌", "ok perfect nice"), (2, "🤌", "pinched chef kiss"), (2, "✌️", "peace victory"),
    (2, "🤞", "crossed fingers luck"), (2, "🤟", "love you"), (2, "🤙", "call me"),
    (2, "👈", "point left"), (2, "👉", "point right"), (2, "👆", "point up"),
    (2, "👇", "point down"), (2, "☝️", "index up"), (2, "👍", "thumbs up like yes ok"),
    (2, "👎", "thumbs down dislike no"), (2, "✊", "fist power"), (2, "👊", "fist bump punch"),
    (2, "👏", "clap applause"), (2, "🙌", "raising hands praise"), (2, "🫶", "heart hands"),
    (2, "🤲", "palms up dua pray"), (2, "🤝", "handshake deal"), (2, "🙏", "pray thank please"),
    (2, "✍️", "writing hand pen"), (2, "💪", "muscle strong gym"), (2, "👀", "eyes look watch"),
    (2, "👁️", "eye see"), (2, "🧠", "brain smart mind"), (2, "🗣️", "speaking voice"),
    (2, "👤", "user profile"), (2, "👥", "users group"), (2, "👶", "baby"),
    (2, "👦", "boy"), (2, "👧", "girl"), (2, "👨", "man"), (2, "👩", "woman"),
    (2, "🧔", "bearded man"), (2, "🧕", "hijab headscarf woman"), (2, "👨‍💻", "coder developer tech"),
    (2, "👩‍💻", "woman coder developer"), (2, "👨‍🏫", "teacher professor"), (2, "👨‍🎓", "student graduate"),
    (2, "👨‍⚕️", "doctor medic"), (2, "👑", "crown king royal"), (2, "🎓", "graduation cap"),
    (2, "🕶️", "sunglasses cool"), (2, "🏃", "running"), (2, "🚶", "walking"),
    # 3: Animals & Nature
    (3, "🦁", "lion king"), (3, "🐯", "tiger"), (3, "🐺", "wolf"), (3, "🦊", "fox"),
    (3, "🐶", "dog puppy"), (3, "🐱", "cat kitty"), (3, "🐼", "panda"), (3, "🐻", "bear"),
    (3, "🐴", "horse"), (3, "🐫", "camel desert"), (3, "🐘", "elephant"), (3, "🐍", "snake cobra python"),
    (3, "🦅", "eagle bird"), (3, "🦉", "owl wisdom"), (3, "🕊️", "dove peace"), (3, "🦋", "butterfly"),
    (3, "🐝", "bee honey"), (3, "🐢", "turtle"), (3, "🐬", "dolphin"), (3, "🦈", "shark"),
    (3, "🌹", "rose flower red"), (3, "🌸", "cherry blossom"), (3, "🌺", "hibiscus"), (3, "🌻", "sunflower"),
    (3, "🌿", "herb leaf green"), (3, "🍀", "clover luck"), (3, "🌱", "seedling grow"), (3, "🌲", "tree pine"),
    (3, "🌴", "palm tree"), (3, "🌵", "cactus"), (3, "🌍", "earth globe world"), (3, "🌏", "earth asia"),
    (3, "☀️", "sun sunny"), (3, "🌤️", "sun cloud"), (3, "☁️", "cloud"), (3, "🌧️", "rain"),
    (3, "⛈️", "thunderstorm"), (3, "❄️", "snowflake winter"), (3, "🌈", "rainbow"), (3, "🌙", "crescent moon islam"),
    (3, "🌕", "full moon"), (3, "⭐", "star"), (3, "🌟", "glowing star"), (3, "✨", "sparkles magic"),
    (3, "⚡", "lightning fast"), (3, "🔥", "fire flame hot lit"), (3, "💧", "droplet water"), (3, "🌊", "ocean wave"),
    # 4: Food & Drink
    (4, "☕", "coffee chai tea hot"), (4, "🍵", "green tea"), (4, "🧋", "boba tea"), (4, "🥛", "milk"),
    (4, "🥤", "cold drink"), (4, "🧊", "ice cube"), (4, "🍎", "apple fruit"), (4, "🍊", "orange"),
    (4, "🍋", "lemon"), (4, "🍌", "banana"), (4, "🍉", "watermelon"), (4, "🍇", "grapes"),
    (4, "🍓", "strawberry"), (4, "🥭", "mango"), (4, "🍍", "pineapple"), (4, "🥥", "coconut"),
    (4, "🌶️", "spicy chili"), (4, "🍞", "bread"), (4, "🍳", "egg fried"), (4, "🍔", "burger"),
    (4, "🍟", "fries"), (4, "🍕", "pizza"), (4, "🥪", "sandwich"), (4, "🌯", "wrap shawarma"),
    (4, "🍛", "curry rice biryani"), (4, "🍜", "noodles ramen"), (4, "🍗", "chicken"), (4, "🍿", "popcorn"),
    (4, "🍫", "chocolate"), (4, "🍪", "cookie biscuit"), (4, "🍩", "donut"), (4, "🍰", "cake"),
    (4, "🎂", "birthday cake"), (4, "🍦", "ice cream"), (4, "🍨", "kulfi dessert"), (4, "🍯", "honey"),
    # 5: Travel & Places
    (5, "🕌", "mosque masjid islam"), (5, "🕋", "kaaba makkah mecca"), (5, "🏠", "house home"),
    (5, "🏡", "home garden"), (5, "🏢", "office building"), (5, "🏫", "school academy"),
    (5, "🏥", "hospital medical"), (5, "🏪", "shop store"), (5, "🏙️", "city skyline"),
    (5, "🏔️", "snow mountain"), (5, "🏖️", "beach"), (5, "🏜️", "desert"), (5, "🗺️", "world map"),
    (5, "🧭", "compass"), (5, "🚗", "car"), (5, "🚕", "taxi"), (5, "🚌", "bus"),
    (5, "🚆", "train metro"), (5, "🏍️", "motorcycle bike"), (5, "🚲", "bicycle"),
    (5, "✈️", "airplane flight"), (5, "🚀", "rocket launch fast"), (5, "⛵", "boat"),
    (5, "⛽", "fuel petrol"), (5, "🚦", "traffic light"), (5, "📍", "location pin"),
    # 6: Activities
    (6, "🎉", "party popper celebrate"), (6, "🎊", "confetti"), (6, "🎈", "balloon"), (6, "🎁", "gift present"),
    (6, "🏆", "trophy win cup"), (6, "🥇", "gold medal first"), (6, "🥈", "silver medal"), (6, "🥉", "bronze medal"),
    (6, "🎯", "target goal"), (6, "🎮", "game controller"), (6, "🕹️", "joystick"), (6, "🎲", "dice ludo game"),
    (6, "♟️", "chess strategy"), (6, "🧩", "puzzle"), (6, "🏏", "cricket"), (6, "⚽", "football soccer"),
    (6, "🏀", "basketball"), (6, "🏸", "badminton"), (6, "🥊", "boxing"), (6, "🎨", "paint design art"),
    (6, "🎬", "movie video"), (6, "🎤", "mic voice"), (6, "🎧", "headphones"), (6, "🎵", "music note"),
    # 7: Objects
    (7, "💻", "laptop pc code"), (7, "🖥️", "desktop monitor"), (7, "⌨️", "keyboard"), (7, "🖱️", "mouse"),
    (7, "🖨️", "printer"), (7, "📱", "phone mobile"), (7, "🔋", "battery"), (7, "🔌", "plug"),
    (7, "💾", "save disk"), (7, "📷", "camera photo"), (7, "📹", "video camera"), (7, "🔍", "search magnifier"),
    (7, "💡", "bulb idea"), (7, "🔦", "torch flashlight"), (7, "📖", "book read study"), (7, "📚", "books library"),
    (7, "📝", "memo note write"), (7, "📄", "document file"), (7, "📁", "folder"), (7, "📂", "open folder"),
    (7, "📋", "clipboard"), (7, "📌", "pin pushpin"), (7, "📎", "attach clip"), (7, "✂️", "scissors snip cut"),
    (7, "✏️", "pencil edit"), (7, "🖊️", "pen"), (7, "📅", "calendar date"), (7, "📊", "chart stats"),
    (7, "📈", "growth chart up"), (7, "📉", "chart down"), (7, "📧", "email mail"), (7, "📦", "package box"),
    (7, "🔒", "locked password"), (7, "🔓", "unlocked"), (7, "🔑", "key password"), (7, "🛡️", "shield security"),
    (7, "⚙️", "gear settings"), (7, "🔧", "wrench fix"), (7, "🔨", "hammer build"), (7, "🛠️", "tools"),
    (7, "🧪", "lab science"), (7, "🔬", "microscope"), (7, "⏰", "alarm clock"), (7, "⏱️", "stopwatch timer"),
    (7, "⏳", "hourglass wait"), (7, "💰", "money bag cash"), (7, "💵", "dollar cash"), (7, "💳", "card payment"),
    (7, "🧾", "receipt bill"), (7, "🗑️", "trash delete"),
    # 8: Symbols & Flags
    (8, "✅", "check done yes ok"), (8, "☑️", "checkbox"), (8, "✔️", "tick check"), (8, "❌", "cross no wrong"),
    (8, "➕", "plus add"), (8, "➖", "minus"), (8, "➗", "divide"), (8, "✖️", "multiply"),
    (8, "⚠️", "warning alert"), (8, "🚫", "ban no"), (8, "⛔", "stop entry"), (8, "❗", "exclamation"),
    (8, "❓", "question help"), (8, "ℹ️", "info"), (8, "🔴", "red dot"), (8, "🟠", "orange dot"),
    (8, "🟡", "yellow dot"), (8, "🟢", "green online"), (8, "🔵", "blue dot"), (8, "🟣", "purple dot"),
    (8, "⚫", "black dot"), (8, "⚪", "white dot"), (8, "🔺", "triangle up"), (8, "🔻", "triangle down"),
    (8, "➡️", "right arrow"), (8, "⬅️", "left arrow"), (8, "⬆️", "up arrow"), (8, "⬇️", "down arrow"),
    (8, "🔄", "refresh sync"), (8, "🔁", "repeat"), (8, "▶️", "play"), (8, "⏸️", "pause"),
    (8, "🔔", "bell alert"), (8, "🔕", "mute silent"), (8, "🔊", "volume"), (8, "📶", "wifi signal"),
    (8, "♻️", "recycle"), (8, "☪️", "crescent star islam"), (8, "🇮🇳", "india flag"), (8, "🇵🇸", "palestine flag"),
    (8, "🇸🇦", "saudi flag"), (8, "🇹🇷", "turkey flag"), (8, "🇦🇪", "uae dubai flag"), (8, "🇵🇰", "pakistan flag"),
    (8, "🇧🇩", "bangladesh flag"), (8, "🇲🇾", "malaysia flag"), (8, "🇮🇩", "indonesia flag"),
    (8, "🇬🇧", "uk flag"), (8, "🇺🇸", "usa flag"), (8, "🇯🇵", "japan flag"),
]

KAOMOJIS = [
    # 0: Classic
    (0, r"¯\_(ツ)_/¯", "shrug whatever dunno classic"), (0, "( ͡° ͜ʖ ͡°)", "lenny smirk classic"),
    (0, "(•_•)", "poker face neutral"), (0, "( •_•)>⌐■-■", "cool shades"),
    (0, "(⌐■_■)", "deal with it cool"), (0, "ಠ_ಠ", "disapproval serious stare"),
    (0, "(¬_¬)", "side eye annoyed"), (0, "(￣ー￣)", "smug poker calm"),
    (0, "(-_-)", "bored tired"), (0, "(._.)", "awkward"), (0, "ʕ•ᴥ•ʔ", "bear cute"),
    # 1: Happy
    (1, "(◕‿◕)", "happy smile"), (1, "(^▽^)", "happy grin"), (1, "(*^▽^*)", "super happy"),
    (1, "ヽ(^o^)丿", "cheer hooray"), (1, "╰(*°▽°*)╯", "excited celebrate"),
    (1, "(≧▽≦)", "overjoyed laugh"), (1, "(^‿^)", "gentle smile"), (1, "(◠‿◠)", "calm happy"),
    (1, "＼(^o^)／", "yay hands up"), (1, "d(^_^)b", "thumbs up good"),
    # 2: Greeting
    (2, "(・∀・)ノ", "hello hi wave"), (2, "( ^_^)／", "hi greeting"),
    (2, "o(*￣▽￣*)ブ", "cheerful hello"), (2, "( ´ ▽ ` )ﾉ", "hey friendly wave"),
    (2, "(^_^)/~~", "bye goodbye"), (2, "(*・ω・)ﾉ", "hi cute wave"),
    (2, "(o´∀`o)ﾉ", "welcome"), (2, "(￣^￣)ゞ", "salute yes sir"), (2, "(｀・ω・´)ゞ", "salute ready"),
    # 3: Cute
    (3, "(｡♥‿♥｡)", "love heart eyes"), (3, "(づ｡◕‿‿◕｡)づ", "hug embrace"),
    (3, "(✿◠‿◠)", "flower calm cute"), (3, "(◕ᴗ◕✿)", "cute smile"),
    (3, "(つ≧▽≦)つ", "big hug"), (3, "(ﾉ◕ヮ◕)ﾉ*:･ﾟ✧", "magic sparkles"),
    (3, "(●'◡'●)", "sweet blush"), (3, "(=^･ω･^=)", "cat kitty"), (3, "(♡˙︶˙♡)", "love hearts"),
    # 4: Sad
    (4, "(ಥ_ಥ)", "cry tears sad"), (4, "(T_T)", "crying sad"), (4, "(╥﹏╥)", "sobbing sad"),
    (4, "(；′⌒`)", "sad tear"), (4, "(｡•́︿•̀｡)", "pout down"),
    (4, "(´；ω；`)", "teary sad"), (4, "(μ_μ)", "disappointed"), (4, "(｡╯︵╰｡)", "lonely sad"),
    # 5: Angry
    (5, "(╯°□°）╯︵ ┻━┻", "table flip angry rage"), (5, "┬─┬ノ( º _ ºノ)", "put table back calm"),
    (5, "(╬ Ò﹏Ó)", "furious mad"), (5, "(ノಠ益ಠ)ノ", "rage yell"),
    (5, "(ง •̀_•́)ง", "fight determined"), (5, "(｀皿´＃)", "grrr annoyed"), (5, "(-_-メ)", "irritated glare"),
    # 6: Surprise
    (6, "(⊙_⊙)", "shocked wide eyes"), (6, "(O_O;)", "sweat shocked"),
    (6, "(・_・;)", "nervous confused"), (6, "(°ロ°)", "jaw drop stunned"),
    (6, "Σ(°△°|||)", "startled gasp"), (6, "(?_?)", "question confused"), (6, "w(°ｏ°)w", "woah amazed"),
]

SYMBOLS = [
    # 0: General Punctuation
    (0, "•", "bullet dot"), (0, "·", "middle dot"), (0, "‣", "triangle bullet"),
    (0, "–", "en dash"), (0, "—", "em dash"), (0, "…", "ellipsis dots"),
    (0, "“", "left double quote"), (0, "”", "right double quote"),
    (0, "‘", "left single quote"), (0, "’", "right single quote"),
    (0, "«", "left angle quote"), (0, "»", "right angle quote"),
    (0, "©", "copyright"), (0, "®", "registered"), (0, "™", "trademark tm"),
    (0, "§", "section"), (0, "¶", "paragraph"), (0, "†", "dagger"), (0, "‡", "double dagger"),
    (0, "°", "degree temp angle"), (0, "′", "prime feet"), (0, "″", "double prime inch"),
    (0, "‰", "per mille"), (0, "№", "numero number"), (0, "※", "reference"),
    (0, "¿", "inverted question"), (0, "¡", "inverted exclamation"), (0, "¦", "broken bar"),
    # 1: Currency Symbols
    (1, "₹", "rupee indian inr money"), (1, "$", "dollar usd money"), (1, "€", "euro eur"),
    (1, "£", "pound gbp"), (1, "¥", "yen yuan jpy"), (1, "¢", "cent"),
    (1, "₩", "won korean"), (1, "₺", "lira turkish"), (1, "₽", "ruble russian"),
    (1, "₿", "bitcoin btc"), (1, "﷼", "riyal sar arabic"), (1, "₨", "rupee rs"),
    (1, "৳", "taka bangladesh"), (1, "₫", "dong"), (1, "₦", "naira"),
    (1, "₱", "peso"), (1, "฿", "baht"), (1, "₴", "hryvnia"), (1, "¤", "currency"),
    # 2: Latin Symbols
    (2, "á", "a acute"), (2, "à", "a grave"), (2, "â", "a circumflex"), (2, "ä", "a umlaut"),
    (2, "ã", "a tilde"), (2, "å", "a ring"), (2, "æ", "ae ligature"), (2, "ç", "c cedilla"),
    (2, "é", "e acute"), (2, "è", "e grave"), (2, "ê", "e circumflex"), (2, "ë", "e umlaut"),
    (2, "í", "i acute"), (2, "î", "i circumflex"), (2, "ï", "i umlaut"), (2, "ñ", "n tilde"),
    (2, "ó", "o acute"), (2, "ô", "o circumflex"), (2, "ö", "o umlaut"), (2, "ø", "o slash"),
    (2, "œ", "oe ligature"), (2, "ú", "u acute"), (2, "û", "u circumflex"), (2, "ü", "u umlaut"),
    (2, "ß", "sharp s german"), (2, "ª", "ordinal a"), (2, "º", "ordinal o"),
    # 3: Geometric & Arrows
    (3, "→", "right arrow"), (3, "←", "left arrow"), (3, "↑", "up arrow"), (3, "↓", "down arrow"),
    (3, "↔", "left right arrow"), (3, "↕", "up down arrow"), (3, "↗", "up right arrow"),
    (3, "↘", "down right arrow"), (3, "↙", "down left arrow"), (3, "↖", "up left arrow"),
    (3, "⇒", "double right arrow implies"), (3, "⇐", "double left arrow"), (3, "⇔", "iff double arrow"),
    (3, "➜", "heavy right arrow"), (3, "➤", "arrowhead right"), (3, "↩", "return arrow"),
    (3, "↺", "undo"), (3, "↻", "redo"), (3, "✓", "check tick"), (3, "✔", "heavy tick"),
    (3, "✕", "cross x"), (3, "✖", "heavy cross"), (3, "★", "filled star"), (3, "☆", "outline star"),
    (3, "■", "black square"), (3, "□", "white square"), (3, "▪", "small square"), (3, "●", "black circle"),
    (3, "○", "white circle"), (3, "◆", "black diamond"), (3, "◇", "white diamond"),
    (3, "▲", "up triangle"), (3, "▼", "down triangle"), (3, "◄", "left triangle"), (3, "►", "right triangle"),
    # 4: Math Symbols
    (4, "±", "plus minus"), (4, "×", "multiply times"), (4, "÷", "divide"),
    (4, "≠", "not equal"), (4, "≈", "approx almost equal"), (4, "≡", "identical"),
    (4, "≤", "less than equal"), (4, "≥", "greater than equal"), (4, "∞", "infinity"),
    (4, "√", "square root"), (4, "∛", "cube root"), (4, "∑", "sum sigma"), (4, "∏", "product"),
    (4, "∫", "integral"), (4, "∂", "partial derivative"), (4, "∆", "delta"), (4, "∇", "nabla"),
    (4, "∝", "proportional"), (4, "∠", "angle"), (4, "⊥", "perpendicular"), (4, "∥", "parallel"),
    (4, "∴", "therefore"), (4, "∵", "because"), (4, "∈", "element of"), (4, "∉", "not element"),
    (4, "⊂", "subset"), (4, "⊃", "superset"), (4, "∪", "union"), (4, "∩", "intersection"),
    (4, "∅", "empty set"), (4, "∀", "for all"), (4, "∃", "exists"), (4, "¬", "not"),
    (4, "∧", "and"), (4, "∨", "or"), (4, "⊕", "xor"),
    (4, "¼", "quarter 1/4"), (4, "½", "half 1/2"), (4, "¾", "three quarter 3/4"),
    (4, "⁰", "sup 0"), (4, "¹", "sup 1"), (4, "²", "squared sup 2"), (4, "³", "cubed sup 3"), (4, "ⁿ", "sup n"),
    # 5: Supplemental & Technical
    (5, "⌘", "command key"), (5, "⌥", "option alt"), (5, "⇧", "shift key"), (5, "⌃", "ctrl key"),
    (5, "⏎", "enter return"), (5, "⌫", "backspace"), (5, "⌦", "delete"), (5, "⎋", "escape esc"),
    (5, "⇥", "tab key"), (5, "☰", "menu"), (5, "⋮", "more vertical"), (5, "⋯", "more horizontal"),
    (5, "⚙", "gear settings"), (5, "⚡", "voltage"), (5, "⌚", "watch"), (5, "⌛", "hourglass"),
    (5, "☎", "phone"), (5, "✉", "mail"), (5, "✂", "scissors"), (5, "✎", "pencil"),
    (5, "♪", "music note"), (5, "♫", "music notes"), (5, "♠", "spade"), (5, "♥", "heart"),
    (5, "♦", "diamond"), (5, "♣", "club"), (5, "♔", "chess king"), (5, "♕", "chess queen"),
    (5, "☀", "sun"), (5, "☁", "cloud"), (5, "☂", "umbrella"), (5, "☃", "snowman"),
    (5, "☠", "skull"), (5, "☢", "radioactive"), (5, "☣", "biohazard"),
    # 6: Language (Islamic/Arabic + Greek + Indic)
    (6, "﷽", "bismillah arabic islamic"), (6, "ﷺ", "sallallahu alayhi wasallam muhammad durood"),
    (6, "ﷻ", "jalla jalaluhu allah islamic"), (6, "ﷲ", "allah arabic islamic"),
    (6, "ﷴ", "muhammad arabic islamic"), (6, "۝", "ayah quran islamic"),
    (6, "۞", "rub hizb quran islamic"), (6, "☪", "crescent star islam"),
    (6, "α", "alpha greek"), (6, "β", "beta greek"), (6, "γ", "gamma greek"), (6, "δ", "delta greek"),
    (6, "ε", "epsilon greek"), (6, "θ", "theta greek"), (6, "λ", "lambda greek"), (6, "μ", "mu micro greek"),
    (6, "π", "pi greek math"), (6, "ρ", "rho greek"), (6, "σ", "sigma greek"), (6, "τ", "tau greek"),
    (6, "φ", "phi greek"), (6, "ψ", "psi greek"), (6, "ω", "omega greek"),
    (6, "Γ", "capital gamma"), (6, "Δ", "capital delta"), (6, "Θ", "capital theta"),
    (6, "Λ", "capital lambda"), (6, "Π", "capital pi"), (6, "Σ", "capital sigma"),
    (6, "Φ", "capital phi"), (6, "Ψ", "capital psi"), (6, "Ω", "capital omega ohm"),
    (6, "ॐ", "om devanagari"), (6, "।", "danda purna viram"),
]

def emit_table(name, rows):
    out = [f"static const CatEntry {name}[] = {{"]
    for cat, g, kw in rows:
        out.append(f"    {{ {cat}, {c_str(g)}, {c_str(kw)} }},")
    out.append("};")
    out.append(f"static const int {name}_COUNT = (int)(sizeof({name}) / sizeof({name}[0]));")
    return "\n".join(out)

hdr = (
    "#ifndef HIKMAH_CLIPBOARD_CATALOG_H\n"
    "#define HIKMAH_CLIPBOARD_CATALOG_H\n\n"
    "typedef struct {\n"
    "    int cat;\n"
    "    const char *glyph;\n"
    "    const char *kw;\n"
    "} CatEntry;\n\n"
    "static const char *HC_EMOJI_CAT_NAMES[9] = {\n"
    '    "Most Recently Used", "Smileys & Emotion", "People & Body", "Animals & Nature",\n'
    '    "Food & Drink", "Travel & Places", "Activities", "Objects", "Symbols & Flags"\n'
    "};\n\n"
    "static const char *HC_KAOMOJI_CAT_NAMES[7] = {\n"
    '    "Classic", "Happy", "Greeting", "Cute", "Sad", "Angry", "Surprise"\n'
    "};\n\n"
    "static const char *HC_SYM_CAT_NAMES[7] = {\n"
    '    "Punctuation", "Currency", "Latin", "Arrows & Shapes", "Math", "Technical", "Islamic & Greek"\n'
    "};\n\n"
    + emit_table("HC_EMOJIS", EMOJIS) + "\n\n"
    + emit_table("HC_KAOMOJIS", KAOMOJIS) + "\n\n"
    + emit_table("HC_SYMBOLS", SYMBOLS) + "\n\n"
    "#endif\n"
)

open(sys.argv[1], "w").write(hdr)
print(f"[OK] Generated {sys.argv[1]} -> {len(EMOJIS)} Emojis | {len(KAOMOJIS)} Kaomoji | {len(SYMBOLS)} Symbols")
PY_GEN_CAT

# 2. Update hikmah-clipboard.h -> v2.0.0
cat << 'H2_EOF' > "$SRC_CLIP/hikmah-clipboard.h"
#ifndef HIKMAH_CLIPBOARD_H
#define HIKMAH_CLIPBOARD_H

#define _GNU_SOURCE
#include <ctype.h>
#include <errno.h>
#include <gdk/gdkkeysyms.h>
#include <gdk/gdkx.h>
#include <gtk/gtk.h>
#include <math.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>
#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/keysym.h>
#include <X11/extensions/XTest.h>

#define HC_VER            "2.0.0"
#define HC_DEFAULT_ACCENT "#0078d7"
#define HC_MAX_ITEMS      30
#define HC_MAX_RECENT     36
#define HC_MAX_TEXT_BYTES (256 * 1024)

typedef enum {
    CLIP_TEXT  = 0,
    CLIP_IMAGE = 1
} ClipKind;

typedef struct {
    uint64_t hash;
    ClipKind kind;
    bool pinned;
    time_t ts;
    char *text;
    char img_path[640];
    int img_w, img_h;
    GdkPixbuf *thumb;
} ClipItem;

typedef struct {
    GtkWidget *win;
    GtkWidget *card_root;
    GtkWidget *tab_btns[4];       /* 0=Clipboard, 1=Emoji, 2=Kaomoji, 3=Symbols */
    GtkWidget *btn_clear;
    GtkWidget *search_entry;
    GtkWidget *stack;
    GtkWidget *clip_list_box;
    GtkWidget *clip_scroll;
    GtkWidget *emoji_flow;
    GtkWidget *kao_flow;
    GtkWidget *sym_flow;
    GtkWidget *cat_bar;
    GtkWidget *lbl_cat_title;
    GtkWidget *lbl_footer;
    GtkCssProvider *css_prov;

    int active_tab;               /* 0..3 */
    int emoji_cat;                /* 0=Recent, 1..8 */
    int kao_cat;                  /* 0..6 */
    int sym_cat;                  /* 0..6 */
    bool popup_open;
    bool self_setting;
    bool custom_pos;
    bool dragging_win;
    int saved_x, saved_y;
    guint self_reset_tid;

    Window prev_xwin;
    bool prev_is_terminal;
    guint paste_tid;

    char home_dir[512];
    char sys_conf[640];
    char data_dir[640];
    char store_file[700];
    char recent_file[700];
    char pid_file[256];
    time_t sys_mtime;
    bool sys_dark;
    char accent_hex[16];
    double acc_r, acc_g, acc_b;
    bool accent_is_light;

    ClipItem items[HC_MAX_ITEMS];
    int count;

    char recents[HC_MAX_RECENT][64];
    int recent_cnt;
} ClipApp;

extern volatile sig_atomic_t g_hc_toggle_req;
extern volatile sig_atomic_t g_hc_emoji_req;
extern volatile sig_atomic_t g_hc_quit_req;

uint64_t hc_fnv1a(const void *data, size_t len);
void hc_read_sys_theme(ClipApp *app);
void hc_item_clear(ClipItem *it);
void hc_free_all(ClipApp *app);
void hc_add_text(ClipApp *app, const char *text, bool pinned, time_t ts);
void hc_add_image_pixbuf(ClipApp *app, GdkPixbuf *pb, bool pinned, time_t ts);
void hc_add_image_file(ClipApp *app, const char *path, int w, int h, uint64_t hash, bool pinned, time_t ts);
void hc_toggle_pin(ClipApp *app, int idx);
void hc_delete_item(ClipApp *app, int idx);
void hc_clear_unpinned(ClipApp *app);
void hc_save_persistent(ClipApp *app);
void hc_load_persistent(ClipApp *app);
void hc_record_recent(ClipApp *app, const char *glyph);
void hc_load_recents(ClipApp *app);
void hc_capture_prev_window(ClipApp *app);
void hc_put_text_and_paste(ClipApp *app, const char *text, bool auto_paste);
void hc_put_item_and_paste(ClipApp *app, int idx, bool auto_paste);
void hc_fmt_rel_time(time_t ts, char *out, size_t n);

void hc_ui_apply_css(ClipApp *app);
void hc_ui_init(ClipApp *app);
void hc_ui_rebuild_list(ClipApp *app);
void hc_ui_show_popup(ClipApp *app, int target_tab);
void hc_ui_hide_popup(ClipApp *app);

#endif
H2_EOF

# 3. Patch hc_core.c with SIGUSR2 flag + Most Recently Used (MRU) Persistence
python3 - "$SRC_CLIP/hc_core.c" << 'PY_CORE_V2'
import sys

p = sys.argv[1]
c = open(p).read()

if "g_hc_emoji_req" not in c:
    c = c.replace(
        "volatile sig_atomic_t g_hc_toggle_req = 0;",
        "volatile sig_atomic_t g_hc_toggle_req = 0;\nvolatile sig_atomic_t g_hc_emoji_req  = 0;",
        1
    )

mru_code = r"""
/* ==================== RECENT EMOJIS / SYMBOLS (MRU) ==================== */
void hc_load_recents(ClipApp *app) {
    app->recent_cnt = 0;
    FILE *f = fopen(app->recent_file, "r");
    if (!f) return;
    char ln[128];
    while (fgets(ln, sizeof(ln), f) && app->recent_cnt < HC_MAX_RECENT) {
        ln[strcspn(ln, "\r\n")] = '\0';
        if (ln[0]) snprintf(app->recents[app->recent_cnt++], 64, "%.63s", ln);
    }
    fclose(f);
}

static void hc_save_recents(const ClipApp *app) {
    FILE *f = fopen(app->recent_file, "w");
    if (!f) return;
    for (int i = 0; i < app->recent_cnt; i++) fprintf(f, "%s\n", app->recents[i]);
    fclose(f);
}

void hc_record_recent(ClipApp *app, const char *glyph) {
    if (!glyph || !glyph[0]) return;
    int found = -1;
    for (int i = 0; i < app->recent_cnt; i++) {
        if (strcmp(app->recents[i], glyph) == 0) { found = i; break; }
    }
    if (found == 0) return;
    if (found > 0) {
        char tmp[64];
        snprintf(tmp, sizeof(tmp), "%.63s", app->recents[found]);
        for (int i = found; i > 0; i--) snprintf(app->recents[i], 64, "%.63s", app->recents[i - 1]);
        snprintf(app->recents[0], 64, "%.63s", tmp);
    } else {
        int lim = (app->recent_cnt < HC_MAX_RECENT) ? app->recent_cnt : (HC_MAX_RECENT - 1);
        for (int i = lim; i > 0; i--) snprintf(app->recents[i], 64, "%.63s", app->recents[i - 1]);
        snprintf(app->recents[0], 64, "%.63s", glyph);
        if (app->recent_cnt < HC_MAX_RECENT) app->recent_cnt++;
    }
    hc_save_recents(app);
}
"""

if "void hc_record_recent(" not in c:
    c = c.rstrip() + "\n" + mru_code

open(p, "w").write(c)
print("[OK] Patched hc_core.c -> v2.0.0 (SIGUSR2 + MRU Recent Persistence)")
PY_CORE_V2

echo "=================================================================="
echo "  STEP 2/4 COMPLETE! Offline Unicode Catalog Ready (v2.0.0)."
echo "=================================================================="
