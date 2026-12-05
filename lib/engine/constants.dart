/// Physical constants shared with the server engine.
///
/// DETERMINISM CONTRACT: every value mirrors
/// `backend/game_engine/constants.py` literally. The simulation only uses
/// `+ - * /` and `sqrt` so Dart and Python produce bit-identical results.
/// Never use trig, `pow` or rounding helpers inside the simulation loop.
library;

const double ballRadius = 0.028575;
const double gravity = 9.81;

const double muSlide = 0.2;
const double muRoll = 0.015;
const double rollDrag = 0.3;
const double muSpin = 0.02;

const double eBall = 0.95;
const double eCushion = 0.8;
const double muCushion = 0.2;
const double cushionSpin = 0.25;

const double dt = 1.0 / 120.0;
const double maxSimTime = 40.0;
const int maxEventsPerStep = 512;
const double vStop = 0.004;
const double uEps = 1e-9;

const double maxShotSpeed = 7.0;
const double minShotSpeed = 0.05;
const double baseTipOffset = 0.45;

const double sqrtHalf = 0.7071067811865476;
const double cornerJawX = 0.7880107536067219;
const double cornerJawY = 0.6156614753256583;
const double sideJawX = 0.17364817766693033;
const double sideJawY = 0.984807753012208;
const double halfSqrt3 = 0.8660254037844386;

const double quantum = 1000000.0;

const int cueBall = 0;
const int eightBall = 8;
const int numBalls = 16;

// Derived values: computed with the same operation order as physics.py.
const double r = ballRadius;
const double r2 = r * r;
const double twoR = 2.0 * r;
const double fourR2 = twoR * twoR;
const double twoSevenths = 2.0 / 7.0;
const double spinK = 2.5 / r;
const double slideDu = 3.5 * muSlide * gravity * dt;
const double slideDv = muSlide * gravity * dt;
const double rollDv = muRoll * gravity * dt;
const double rollDragDt = rollDrag * dt;
const double spinDw = 2.5 * muSpin * gravity / r * dt;
const double halfOnePlusEb = (1.0 + eBall) * 0.5;
const double onePlusEc = 1.0 + eCushion;
const double cushionSpinK = 2.5 * cushionSpin / r;

/// Round to 1e-6 with exact operations only (mirrors `quantize` in Python).
double quantize(double v) => (v * quantum + 0.5).floorToDouble() / quantum;
