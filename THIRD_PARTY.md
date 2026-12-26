# Third-party work in MarkoVox

| What | Where it's used | License |
| --- | --- | --- |
| [LocalWhisper](https://github.com/barronlroth/localwhisper) by Barron Roth | In-keyboard recording and some of the groundwork | MIT, see [LICENSE](LICENSE) |
| [wordfreq](https://github.com/rspeer/wordfreq) by Robyn Speer | `words.txt`, a list of the most common English words | Data under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |
| [symspellpy](https://github.com/mammothb/symspellpy) by mmb L, from [SymSpell](https://github.com/wolfgarbe/SymSpell) by Wolf Garbe | `bigrams.bin`, how often words follow each other, repacked by `make_bigrams.py` | MIT, text below |
| [unicode-emoji-json](https://github.com/muan/unicode-emoji-json) by Mu-An Chiou | `EmojiWords.swift`, the emoji names, with everyday ones added by hand | MIT, text below |

`words.txt` is adapted from wordfreq's data and stays under CC BY-SA 4.0. It isn't covered by this project's MIT license.

## symspellpy

> MIT License
> 
> Copyright (c) 2025 mmb L (Python port https://github.com/mammothb/symspellpy)
> Copyright (c) 2021 Wolf Garbe (Original C# implementation https://github.com/wolfgarbe/SymSpell)
> 
> Permission is hereby granted, free of charge, to any person obtaining a copy
> of this software and associated documentation files (the "Software"), to deal
> in the Software without restriction, including without limitation the rights
> to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
> copies of the Software, and to permit persons to whom the Software is
> furnished to do so, subject to the following conditions:
> 
> The above copyright notice and this permission notice shall be included in all
> copies or substantial portions of the Software.
> 
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
> FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
> AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
> LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
> OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
> SOFTWARE.

## unicode-emoji-json

> The MIT License (MIT)
> 
> Copyright (c) 2019 Mu-An Chiou
> 
> Permission is hereby granted, free of charge, to any person obtaining a copy
> of this software and associated documentation files (the "Software"), to deal
> in the Software without restriction, including without limitation the rights
> to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
> copies of the Software, and to permit persons to whom the Software is
> furnished to do so, subject to the following conditions:
> 
> The above copyright notice and this permission notice shall be included in all
> copies or substantial portions of the Software.
> 
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
> FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
> AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
> LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
> OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
> SOFTWARE.
