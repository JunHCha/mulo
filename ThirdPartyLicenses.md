# Third-Party Licenses

Mulo 자체는 [MIT](LICENSE)로 배포됩니다. 아래는 Mulo에 포함된 제3자 코드의
라이선스이며, 재배포 시 이 고지를 유지해야 합니다.

## AudioCap

`Sources/MuloCore/CoreAudioSupport.swift` 및 `Sources/MuloCore/ProcessTapRouter.swift`의
process tap / aggregate device 생성·해제 코드는
[AudioCap](https://github.com/insidegui/AudioCap)에서 수정·차용했습니다.

```
BSD 2-Clause License

Copyright (c) 2024 Guilherme Rambo

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this
   list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice,
   this list of conditions and the following disclaimer in the documentation
   and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

## FineTune

[FineTune](https://github.com/ronitsingh10/FineTune) (GPL-3)은 아키텍처 조사
목적으로만 참고했으며 코드는 포함하지 않았습니다.
