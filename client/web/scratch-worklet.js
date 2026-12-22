// 판의 홈을 읽는 바늘입니다. 손이 움직이는 빠르기대로 곡을 앞이나 뒤로 읽고, 판을 비비는 소리를 섞습니다.
const RATE = 22050, CHUNK = RATE * 10;

class Groove extends AudioWorkletProcessor {
  constructor() {
    super();
    this.chunks = new Map();
    this.pos = this.aim = 0;     // 지금 읽는 자리와 손이 가리키는 자리(표본)
    this.v = this.aimV = 0;      // 지금 빠르기와 손의 빠르기. 1 이 제 속도, 음수는 거꾸로
    this.age = 0;                // 손 소식이 온 뒤로 지난 표본 수
    this.cruise = false;         // 손을 뗀 판이 스스로 도는 중
    this.on = false;
    this.level = 0;
    this.low = this.pop = 0;
    this.port.onmessage = ({ data: m }) => {
      if (m.type === 'chunk') this.chunks.set(m.n, new Int16Array(m.pcm));
      if (m.type === 'clear') this.chunks.clear();
      if (m.type === 'end') this.on = false;
      if (m.type === 'tick') { this.pop += .5; if (!this.on) this.level = Math.max(this.level, .6); }
      if (m.type === 'move') {
        this.aim = m.secs * RATE;
        if (!this.on) { this.pos = this.aim; this.v = 0; }
        this.aimV = m.speed;
        this.cruise = m.cruise;
        this.age = 0;
        this.on = true;
      }
    };
  }

  at(i) {
    const c = this.chunks.get(Math.floor(i / CHUNK));
    return c && i >= 0 ? (c[i % CHUNK] || 0) / 32768 : 0;
  }

  process(_, [out]) {
    const step = RATE / sampleRate, still = sampleRate * .05;
    const ease = 1 - Math.exp(-1 / (sampleRate * .005)), fade = 1 / (sampleRate * .03);
    for (let i = 0; i < out[0].length; i++) {
      if (!this.cruise && ++this.age > still) this.aimV = 0;
      this.aim += this.aimV * step;
      const want = Math.max(-10, Math.min(10, this.aimV + (this.aim - this.pos) / RATE * 14));
      this.v += (want - this.v) * ease;
      this.pos += this.v * step;
      const at = Math.floor(this.pos), f = this.pos - at, fast = Math.abs(this.v);
      const song = (this.at(at) * (1 - f) + this.at(at + 1) * f) * Math.min(1, fast * 3);
      // 제 속도에서 벗어날수록 바늘이 홈을 긁는 소리가 커집니다.
      const rub = Math.min(1.6, fast) * Math.min(1, Math.abs(this.v - 1) * 2);
      const hiss = Math.random() * 2 - 1;
      this.low += (hiss - this.low) * .35;
      if (Math.random() < rub * 26 / sampleRate) this.pop += (Math.random() - .5) * .7;
      this.pop *= .93;
      this.level += Math.max(-fade, Math.min(fade, (this.on ? 1 : 0) - this.level));
      const y = (song * .95 + (hiss - this.low) * .045 * rub + this.pop * .5) * this.level;
      for (const ch of out) ch[i] = Math.max(-1, Math.min(1, y));
    }
    return true;
  }
}

registerProcessor('solo-groove', Groove);
