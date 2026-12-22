import 'dart:math';
import 'dart:ui' show Offset;

/// 턴테이블 움직임의 계산만 모았습니다. 화면과 시간에 묶이지 않아 그대로 시험할 수 있습니다.

/// 33⅓ rpm 을 도/초로 바꾼 값입니다.
const normalSpeed = 200.0;

/// 판이 멈춘 데서 제 속도까지 오르는 시간과, 제 속도에서 멈출 때까지 걸리는 시간입니다.
const spinUpSecs = 0.8, spinDownSecs = 1.0;

/// 바늘 각도(도)입니다. 받침에 쉬는 자리, 판 바깥 홈, 곡 끝까지 들어가는 폭, 손으로 끌 수 있는 끝입니다.
const armRest = 0.0, armStart = 7.5, armSpan = 23.0, armMax = 32.0;

/// 바늘 끝(헤드의 노란 점)이 받침 축에서 떨어진 거리입니다.
const armTipReach = 207.0;

/// 바깥 홈 앞 이만큼(도)과 바깥 홈 안쪽 이만큼에 놓으면 곡 처음(0:00)에 붙습니다.
/// 손끝으로 바깥 홈을 맞추기 어려워서, 받침에서 조금만 끌어 대충 판 쪽에 놓아도 처음부터 돕니다.
const startSnapBefore = 5.0, startSnapAfter = 1.0;

/// 바늘 각도(도)일 때 바늘 끝이 놓이는 자리입니다.
Offset armTip(Offset pivot, double angleDeg) {
  final a = angleDeg * pi / 180;
  return pivot + Offset(-armTipReach * sin(a), armTipReach * cos(a));
}

/// 손으로 옮긴 바늘 각도를 곡의 자리(0~1)로 바꿉니다. 판 밖이면 null, 처음 근처면 0 에 붙습니다.
/// 바늘을 끄는 손이 느리면 바늘도 그만큼 덜 움직입니다. 빠르게 끌면 손을 그대로 따라가고,
/// 천천히 끌면 손 움직임의 [fineGainMin] 배까지 줄어 곡의 한 지점을 초 단위로 고를 수 있습니다.
const fineGainMin = 0.04, fineSlowDegPerSec = 3.0, fineFastDegPerSec = 30.0;

double fineGain(double degPerSec) {
  final speed = degPerSec.abs();
  if (speed <= fineSlowDegPerSec) return fineGainMin;
  if (speed >= fineFastDegPerSec) return 1;
  final t =
      (speed - fineSlowDegPerSec) / (fineFastDegPerSec - fineSlowDegPerSec);
  return fineGainMin + (1 - fineGainMin) * t;
}

/// 미세 조정 중에는 시각을 0.1초까지 보여 줍니다. 예: 1:23.4
String formatTimeFine(double seconds) {
  final s = seconds.isFinite && seconds > 0 ? seconds : 0.0;
  final whole = s.floor();
  final tenth = ((s - whole) * 10).floor();
  return '${whole ~/ 60}:${(whole % 60).toString().padLeft(2, '0')}.$tenth';
}

/// [fine] 이면 처음 근처에서도 붙지 않습니다. 천천히 맞추는 손을 방해하지 않습니다.
double? armDropFraction(double angleDeg, {bool fine = false}) {
  if (angleDeg < armStart - startSnapBefore) return null;
  if (angleDeg <= armStart + (fine ? 0 : startSnapAfter)) return 0;
  return min(1.0, (angleDeg - armStart) / armSpan);
}

/// 바늘 내려앉음이 끝나고 판이 떨리는 시간입니다.
const rumbleSecs = 0.35;

/// 판을 손으로 돌릴 때 이만큼(초) 지날 때마다 손끝에 틱을 줍니다.
const scrubTickSecs = 2.0;

/// 바늘이 목표와 이만큼(도) 넘게 떨어져 있으면 들어 올린 채로 옮깁니다.
const liftGap = 1.2;

/// 판 속도를 한 프레임 진행합니다. 손으로 튕겨 제 속도를 넘으면 마찰처럼 천천히 풀리고,
/// 그 안에서는 모터처럼 일정하게 붙어 올라가거나 관성으로 서서히 멈춥니다.
double spinStep(double speed, double target, double dt) {
  if (speed.abs() > normalSpeed + 0.5) {
    return speed + (target - speed) * min(1.0, dt * 1.2);
  }
  final speedingUp = target.abs() > speed.abs();
  final rate =
      normalSpeed / (speedingUp ? spinUpSecs : spinDownSecs) * dt.abs();
  final diff = target - speed;
  return diff.abs() <= rate ? target : speed + rate * diff.sign;
}

/// 감쇠 용수철을 dt 만큼 진행합니다. 감쇠비가 1 보다 작으면 목표를 살짝 넘었다 돌아옵니다.
({double pos, double vel}) springStep(
  double pos,
  double vel,
  double target,
  double dt, {
  required double stiffness,
  required double dampingRatio,
}) {
  const step = 1 / 240;
  final damping = 2 * dampingRatio * sqrt(stiffness);
  var left = dt;
  while (left > 0) {
    final h = min(step, left);
    vel += (-stiffness * (pos - target) - damping * vel) * h;
    pos += vel * h;
    left -= h;
  }
  return (pos: pos, vel: vel);
}

/// 재생 중이면 곡이 흐른 만큼 바늘이 안쪽으로 들어가고, 멈추면 받침으로 돌아갑니다.
double armAngleFor({required bool playing, required double progress}) =>
    playing ? armStart + armSpan * progress.clamp(0.0, 1.0) : armRest;

/// 바늘을 들어 올릴지(1) 내려놓을지(0)입니다. 손에 들렸거나 목표에서 멀면 듭니다.
double liftTarget({required double armGap, required bool dragging}) =>
    dragging || armGap.abs() > liftGap ? 1.0 : 0.0;

/// 재생 중 바늘의 잔떨림(도)입니다. 박자가 어긋난 사인 셋에, 판 한 바퀴마다 한 번씩
/// 흔들리는 편심을 더해 불규칙하게 보입니다. 크기는 0.8도를 넘지 않습니다.
double armWobble(double t, double rotDeg) {
  const tau = 2 * pi;
  return 0.30 * sin(tau * 0.9 * t) +
      0.16 * sin(tau * 2.3 * t + 1.3) +
      0.08 * sin(tau * 5.7 * t + 0.4) +
      0.14 * sin(rotDeg * pi / 180);
}

/// 바늘이 내려앉은 뒤 t 초에 판이 흔들리는 거리(px)입니다. 빠르게 떨다 금세 잦아듭니다.
Offset rumbleOffset(double t) {
  if (t <= 0 || t >= rumbleSecs) return Offset.zero;
  final amp = 2.4 * exp(-t * 11);
  return Offset(
    amp * sin(t * 2 * pi * 31),
    amp * 0.6 * sin(t * 2 * pi * 23 + 1.1),
  );
}

/// 판 그림자가 숨 쉬듯 커졌다 작아지는 정도입니다. 3.2초 주기로 0 과 1 사이를 오갑니다.
double breath(double t) => 0.5 - 0.5 * cos(2 * pi * t / 3.2);

/// 손으로 돌리는 위치가 몇 번째 틱 칸에 있는지입니다. 칸이 바뀔 때 손끝에 틱을 줍니다.
int scrubTick(double secs) => (secs / scrubTickSecs).floor();

/// 손을 뗀 순간의 판 빠르기(도/초)입니다. [at] 은 판 가운데에서 본 손끝, [velocity] 는 손끝의 빠르기(px/초)입니다.
/// 가운데를 도는 방향의 빠르기만 셉니다. 라벨 가까이에서는 조금만 밀어도 끝없이 빨라지므로 거리를 40 으로 봅니다.
double flingSpeed(Offset at, Offset velocity) {
  final r2 = max(at.distanceSquared, 40.0 * 40.0);
  final around = at.dx * velocity.dy - at.dy * velocity.dx;
  return (around / r2 * 180 / pi).clamp(-flingMax, flingMax);
}

const flingMax = 1800.0;

/// 이보다 느리게 거꾸로 도는 판은 모터가 바로 붙잡아 돌립니다. 살짝 밀린 손이 되감기로 번지지 않습니다.
const flingGrip = 150.0;

/// 손에서 놓인 판을 한 프레임 진행합니다. 거꾸로 튕긴 판은 마찰로 천천히 힘이 빠지며 길게 되감기고,
/// 힘이 다하면 모터가 0.25초 만에 제 속도로 끌어올려 곡이 곧바로 이어집니다.
double coastStep(double speed, double target, double dt) {
  if (speed < -flingGrip) return speed + (120 - speed * .3) * dt;
  if (speed > max(target, normalSpeed) + .5) return spinStep(speed, target, dt);
  final rate = (target > 0 ? 800.0 : normalSpeed / spinDownSecs) * dt;
  final diff = target - speed;
  return diff.abs() <= rate ? target : speed + rate * diff.sign;
}

/// 손에서 놓인 판이 제 속도(또는 멈춤)와 이만큼(도/초) 안으로 들어오면 원래 재생에 넘깁니다.
const coastDone = 16.0;
