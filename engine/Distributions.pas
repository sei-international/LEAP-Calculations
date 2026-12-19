// =============================================================================
//  LEAP: Low Emissions Analysis Platform
//  https://leap.sei.org
//
//  Unit:       Distributions
//  Purpose:    Probability distributions used by stochastic (Monte Carlo) calculations.
//  Form file:  none
//  Author:     Charles Heaps (leap@sei.org)
//  Copyright:  (c) Stockholm Environment Institute
//
//  Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in
//  compliance with the License. You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
//  Unless required by applicable law or agreed to in writing, software distributed under the License is
//  distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and limitations under the License.
// =============================================================================

unit Distributions;

// Probability distributions for LEAP's stochastic (Monte Carlo) calculations.
//
// Everything here is plain math with no LEAP dependencies, so Leap.exe and
// LEAPCalc.exe share it and it can be exercised on its own. It covers:
//   - the distribution names a user may type in Vary(...) and their aliases,
//   - the number and meaning of each distribution's parameters, with checks,
//   - the inverse cumulative distribution function of each one, which turns a
//     uniform sample U in (0,1) into a value. Every sampler goes through its
//     inverse CDF so that two variables given the SAME U land at the same
//     percentile (that is how VaryGroup ties them together) and so that
//     stratified sampling later only has to choose the U values,
//   - the hash that turns (seed, run, call site, ...) into U without any random
//     number generator state, so a sample is reproducible in any process and in
//     any evaluation order.
//
// Parameterizations follow Oracle Crystal Ball where it has a counterpart, with
// one deliberate difference: Lognormal takes the mean and standard deviation of
// the lognormal variable itself (the numbers a modeler knows), not of its
// logarithm.
//
// CGH 2026-10-25

interface

uses
  SysUtils, Math;

type
  TDistKind = (dkNone, dkNormal, dkLognormal, dkUniform, dkTriangular, dkBetaPERT, dkBeta, dkExponential, dkGamma, dkLogistic, dkMaxExtreme, dkMinExtreme, dkPareto, dkStudentT, dkWeibull, dkBernoulli, dkPoisson, dkBinomial, dkDiscrete);

  TDistParams = array of Double;

const
  FirstRealDist = dkNormal;
  LastDist = dkDiscrete;

function DistributionFromName(const Name: string): TDistKind;
function DistributionName(Kind: TDistKind): string;
function DistributionNameList: string; // every canonical name, comma separated, for error messages
function DistributionParamCount(Kind: TDistKind): integer; // -1 for Discrete, which takes value, probability pairs
function DistributionParamNames(Kind: TDistKind): string; // e.g. 'Mean, Std Dev'
function CheckDistributionParams(Kind: TDistKind; const P: TDistParams; out Problem: string): boolean;
function DistributionInverseCDF(Kind: TDistKind; const P: TDistParams; U: Double): Double;
function DistributionMean(Kind: TDistKind; const P: TDistParams): Double; // NaN when undefined
function DistributionIsDiscrete(Kind: TDistKind): boolean;

// The cumulative probability at X: P(value <= X), or P(value < X) when Strict. For the
// continuous distributions it is found from the inverse CDF by bisection. Truncation uses it:
// a sample limited to [Min, Max] maps U into [CDF(Min, strict), CDF(Max)] first.
function DistributionCDF(Kind: TDistKind; const P: TDistParams; X: Double; Strict: boolean): Double;

// Standard normal quantile (Acklam's rational approximation, relative error about 1e-9)
function InvNormalCDF(U: Double): Double;

// Special functions used by the numeric inverses. Public so a later distribution-fitting
// step can reuse them.
function LnGamma(X: Double): Double;
function RegularizedGammaP(A, X: Double): Double; // P(a,x), the gamma CDF with scale 1
function RegularizedBeta(X, A, B: Double): Double; // I_x(a,b), the beta CDF

// Hashing: FNV-1a 64-bit over the bytes fed in, then a final mix. Hash64ToUnit maps
// the 64-bit value to a double strictly inside (0,1).
const
  Hash64Offset: UInt64 = UInt64(14695981039346656037);

function Hash64Combine(H: UInt64; V: UInt64): UInt64;
function Hash64Str(H: UInt64; const S: string): UInt64; // case-sensitive; callers lowercase first when needed
function Hash64ToUnit(H: UInt64): Double;

implementation

const
  EulerGamma = 0.57721566490153286;
  UEpsilon = 1E-12; // keep U away from the ends where Ln() and the quantiles blow up

// ---------------------------------------------------------------------------
// Names
// ---------------------------------------------------------------------------

function DistributionFromName(const Name: string): TDistKind;
var
  N: string;
begin
  N := LowerCase(Trim(Name));
  N := StringReplace(N, ' ', '', [rfReplaceAll]);
  N := StringReplace(N, '-', '', [rfReplaceAll]);
  N := StringReplace(N, '''', '', [rfReplaceAll]);
  Result := dkNone;
  if (N = 'normal') or (N = 'n') or (N = 'gaussian') or (N = 'gauss') then
    Result := dkNormal
  else if (N = 'lognormal') or (N = 'ln') or (N = 'lognorm') then
    Result := dkLognormal
  else if (N = 'uniform') or (N = 'u') or (N = 'flat') or (N = 'rectangular') then
    Result := dkUniform
  else if (N = 'triangular') or (N = 't') or (N = 'tri') or (N = 'triangle') then
    Result := dkTriangular
  else if (N = 'betapert') or (N = 'pert') or (N = 'bp') then
    Result := dkBetaPERT
  else if (N = 'beta') or (N = 'b') then
    Result := dkBeta
  else if (N = 'exponential') or (N = 'exp') or (N = 'e') then
    Result := dkExponential
  else if (N = 'gamma') or (N = 'g') then
    Result := dkGamma
  else if (N = 'logistic') or (N = 'logis') then
    Result := dkLogistic
  else if (N = 'maxextreme') or (N = 'maximumextreme') or (N = 'gumbel') or (N = 'gumbelmax') or (N = 'extrememax') then
    Result := dkMaxExtreme
  else if (N = 'minextreme') or (N = 'minimumextreme') or (N = 'gumbelmin') or (N = 'extrememin') then
    Result := dkMinExtreme
  else if (N = 'pareto') or (N = 'p') then
    Result := dkPareto
  else if (N = 'studentt') or (N = 'studentst') or (N = 'student') or (N = 'tdist') or (N = 'students') then
    Result := dkStudentT
  else if (N = 'weibull') or (N = 'w') then
    Result := dkWeibull
  else if (N = 'bernoulli') or (N = 'yesno') or (N = 'boolean') or (N = 'coin') then
    Result := dkBernoulli
  else if (N = 'poisson') or (N = 'pois') then
    Result := dkPoisson
  else if (N = 'binomial') or (N = 'binom') or (N = 'bin') then
    Result := dkBinomial
  else if (N = 'discrete') or (N = 'custom') or (N = 'list') or (N = 'table') then
    Result := dkDiscrete;
end;

function DistributionName(Kind: TDistKind): string;
begin
  case Kind of
    dkNormal: Result := 'Normal';
    dkLognormal: Result := 'Lognormal';
    dkUniform: Result := 'Uniform';
    dkTriangular: Result := 'Triangular';
    dkBetaPERT: Result := 'BetaPERT';
    dkBeta: Result := 'Beta';
    dkExponential: Result := 'Exponential';
    dkGamma: Result := 'Gamma';
    dkLogistic: Result := 'Logistic';
    dkMaxExtreme: Result := 'MaxExtreme';
    dkMinExtreme: Result := 'MinExtreme';
    dkPareto: Result := 'Pareto';
    dkStudentT: Result := 'StudentT';
    dkWeibull: Result := 'Weibull';
    dkBernoulli: Result := 'Bernoulli';
    dkPoisson: Result := 'Poisson';
    dkBinomial: Result := 'Binomial';
    dkDiscrete: Result := 'Discrete';
  else
    Result := '';
  end;
end;

function DistributionNameList: string;
var
  K: TDistKind;
begin
  Result := '';
  for K := FirstRealDist to LastDist do
    begin
      if Result <> '' then
        Result := Result + ', ';
      Result := Result + DistributionName(K);
    end;
end;

function DistributionParamCount(Kind: TDistKind): integer;
begin
  case Kind of
    dkNormal, dkLognormal, dkUniform, dkBeta, dkGamma, dkLogistic, dkMaxExtreme, dkMinExtreme, dkPareto, dkWeibull: Result := 2;
    dkTriangular, dkBetaPERT, dkStudentT: Result := 3;
    dkExponential, dkBernoulli, dkPoisson: Result := 1;
    dkBinomial: Result := 2;
    dkDiscrete: Result := -1;
  else
    Result := 0;
  end;
end;

function DistributionParamNames(Kind: TDistKind): string;
begin
  case Kind of
    dkNormal: Result := 'Mean, Std Dev';
    dkLognormal: Result := 'Mean, Std Dev';
    dkUniform: Result := 'Minimum, Maximum';
    dkTriangular: Result := 'Minimum, Likeliest, Maximum';
    dkBetaPERT: Result := 'Minimum, Likeliest, Maximum';
    dkBeta: Result := 'Alpha, Beta';
    dkExponential: Result := 'Mean';
    dkGamma: Result := 'Shape, Scale';
    dkLogistic: Result := 'Mean, Scale';
    dkMaxExtreme: Result := 'Likeliest, Scale';
    dkMinExtreme: Result := 'Likeliest, Scale';
    dkPareto: Result := 'Location, Shape';
    dkStudentT: Result := 'Midpoint, Scale, Degrees of Freedom';
    dkWeibull: Result := 'Shape, Scale';
    dkBernoulli: Result := 'Probability';
    dkPoisson: Result := 'Mean';
    dkBinomial: Result := 'Trials, Probability';
    dkDiscrete: Result := 'Value, Probability, Value, Probability, ...';
  else
    Result := '';
  end;
end;

function CheckDistributionParams(Kind: TDistKind; const P: TDistParams; out Problem: string): boolean;

  function Positive(const V: Double; const What: string): boolean;
  begin
    Result := V > 0;
    if not Result then
      Problem := Format('%s must be greater than zero.', [What]);
  end;

var
  i: integer;
  Sum: Double;
begin
  Problem := '';
  Result := false;
  if Kind = dkDiscrete then
    begin
      if (Length(P) < 2) or Odd(Length(P)) then
        begin
          Problem := 'Discrete needs pairs of a value and its probability (at least one pair).';
          Exit;
        end;
    end
  else if Length(P) <> DistributionParamCount(Kind) then
    begin
      Problem := Format('%s needs %d parameters (%s).', [DistributionName(Kind), DistributionParamCount(Kind), DistributionParamNames(Kind)]);
      Exit;
    end;
  case Kind of
    dkNormal:
      Result := Positive(P[1], 'Std Dev');
    dkLognormal:
      Result := Positive(P[0], 'Mean') and Positive(P[1], 'Std Dev');
    dkUniform:
      begin
        Result := P[1] > P[0];
        if not Result then
          Problem := 'Maximum must be greater than Minimum.';
      end;
    dkTriangular, dkBetaPERT:
      begin
        Result := (P[2] > P[0]) and (P[1] >= P[0]) and (P[1] <= P[2]);
        if not Result then
          Problem := 'Likeliest must lie between Minimum and Maximum, and Minimum below Maximum.';
      end;
    dkBeta:
      Result := Positive(P[0], 'Alpha') and Positive(P[1], 'Beta');
    dkExponential:
      Result := Positive(P[0], 'Mean');
    dkGamma:
      Result := Positive(P[0], 'Shape') and Positive(P[1], 'Scale');
    dkLogistic, dkMaxExtreme, dkMinExtreme:
      Result := Positive(P[1], 'Scale');
    dkPareto:
      Result := Positive(P[0], 'Location') and Positive(P[1], 'Shape');
    dkStudentT:
      Result := Positive(P[1], 'Scale') and Positive(P[2], 'Degrees of Freedom');
    dkWeibull:
      Result := Positive(P[0], 'Shape') and Positive(P[1], 'Scale');
    dkBernoulli:
      begin
        Result := (P[0] >= 0) and (P[0] <= 1);
        if not Result then
          Problem := 'Probability must be between 0 and 1.';
      end;
    dkPoisson:
      Result := Positive(P[0], 'Mean');
    dkBinomial:
      begin
        Result := (P[0] >= 1) and (Frac(P[0]) = 0) and (P[1] >= 0) and (P[1] <= 1);
        if not Result then
          Problem := 'Trials must be a whole number of 1 or more, and Probability between 0 and 1.';
      end;
    dkDiscrete:
      begin
        Sum := 0;
        Result := true;
        i := 1;
        while i <= High(P) do
          begin
            if P[i] < 0 then
              begin
                Result := false;
                Problem := 'A probability is below zero.';
                Exit;
              end;
            Sum := Sum + P[i];
            Inc(i, 2);
          end;
        if Sum <= 0 then
          begin
            Result := false;
            Problem := 'The probabilities add up to zero.';
          end;
      end;
  else
    Problem := 'Unknown distribution.';
  end;
end;

// ---------------------------------------------------------------------------
// Special functions
// ---------------------------------------------------------------------------

function LnGamma(X: Double): Double;
// Lanczos approximation (g = 7, n = 9), good to about 1e-15 for X > 0
const
  C: array [0 .. 8] of Double = (0.99999999999980993, 676.5203681218851, -1259.1392167224028, 771.32342877765313, -176.61502916214059, 12.507343278686905, -0.13857109526572012, 9.9843695780195716E-6, 1.5056327351493116E-7);
var
  A, T, S: Double;
  i: integer;
begin
  if X < 0.5 then
    // reflection
    Result := Ln(Pi / Abs(Sin(Pi * X))) - LnGamma(1 - X)
  else
    begin
      X := X - 1;
      A := C[0];
      T := X + 7.5;
      for i := 1 to 8 do
        A := A + C[i] / (X + i);
      S := 0.5 * Ln(2 * Pi) + (X + 0.5) * Ln(T) - T + Ln(A);
      Result := S;
    end;
end;

function RegularizedGammaP(A, X: Double): Double;
// Series for X < A + 1, continued fraction otherwise (Numerical Recipes gser / gcf)
const
  MaxIter = 500;
  Eps = 1E-14;
  FPMin = 1E-300;
var
  n: integer;
  Sum, Del, Ap, B, C, D, H, An, GLn: Double;
begin
  if X <= 0 then
    begin
      Result := 0;
      Exit;
    end;
  GLn := LnGamma(A);
  if X < A + 1 then
    begin
      Ap := A;
      Sum := 1 / A;
      Del := Sum;
      for n := 1 to MaxIter do
        begin
          Ap := Ap + 1;
          Del := Del * X / Ap;
          Sum := Sum + Del;
          if Abs(Del) < Abs(Sum) * Eps then
            Break;
        end;
      Result := Sum * Exp(-X + A * Ln(X) - GLn);
    end
  else
    begin
      B := X + 1 - A;
      C := 1 / FPMin;
      D := 1 / B;
      H := D;
      for n := 1 to MaxIter do
        begin
          An := -n * (n - A);
          B := B + 2;
          D := An * D + B;
          if Abs(D) < FPMin then
            D := FPMin;
          C := B + An / C;
          if Abs(C) < FPMin then
            C := FPMin;
          D := 1 / D;
          Del := D * C;
          H := H * Del;
          if Abs(Del - 1) < Eps then
            Break;
        end;
      Result := 1 - Exp(-X + A * Ln(X) - GLn) * H;
    end;
  if Result < 0 then
    Result := 0
  else if Result > 1 then
    Result := 1;
end;

function BetaContinuedFraction(X, A, B: Double): Double;
// Numerical Recipes betacf
const
  MaxIter = 500;
  Eps = 1E-14;
  FPMin = 1E-300;
var
  m, m2: integer;
  Aa, C, D, Del, H, Qab, Qam, Qap: Double;
begin
  Qab := A + B;
  Qap := A + 1;
  Qam := A - 1;
  C := 1;
  D := 1 - Qab * X / Qap;
  if Abs(D) < FPMin then
    D := FPMin;
  D := 1 / D;
  H := D;
  for m := 1 to MaxIter do
    begin
      m2 := 2 * m;
      Aa := m * (B - m) * X / ((Qam + m2) * (A + m2));
      D := 1 + Aa * D;
      if Abs(D) < FPMin then
        D := FPMin;
      C := 1 + Aa / C;
      if Abs(C) < FPMin then
        C := FPMin;
      D := 1 / D;
      H := H * D * C;
      Aa := -(A + m) * (Qab + m) * X / ((A + m2) * (Qap + m2));
      D := 1 + Aa * D;
      if Abs(D) < FPMin then
        D := FPMin;
      C := 1 + Aa / C;
      if Abs(C) < FPMin then
        C := FPMin;
      D := 1 / D;
      Del := D * C;
      H := H * Del;
      if Abs(Del - 1) < Eps then
        Break;
    end;
  Result := H;
end;

function RegularizedBeta(X, A, B: Double): Double;
var
  Bt: Double;
begin
  if X <= 0 then
    Result := 0
  else if X >= 1 then
    Result := 1
  else
    begin
      Bt := Exp(LnGamma(A + B) - LnGamma(A) - LnGamma(B) + A * Ln(X) + B * Ln(1 - X));
      if X < (A + 1) / (A + B + 2) then
        Result := Bt * BetaContinuedFraction(X, A, B) / A
      else
        Result := 1 - Bt * BetaContinuedFraction(1 - X, B, A) / B;
    end;
end;

function InvNormalCDF(U: Double): Double;
const
  A: array [0 .. 5] of Double = (-3.969683028665376E+01, 2.209460984245205E+02, -2.759285104469687E+02, 1.383577518672690E+02, -3.066479806614716E+01, 2.506628277459239E+00);
  B: array [0 .. 4] of Double = (-5.447609879822406E+01, 1.615858368580409E+02, -1.556989798598866E+02, 6.680131188771972E+01, -1.328068155288572E+01);
  C: array [0 .. 5] of Double = (-7.784894002430293E-03, -3.223964580411365E-01, -2.400758277161838E+00, -2.549732539343734E+00, 4.374664141464968E+00, 2.938163982698783E+00);
  D: array [0 .. 3] of Double = (7.784695709041462E-03, 3.224671290700398E-01, 2.445134137142996E+00, 3.754408661907416E+00);
  PLow = 0.02425;
  PHigh = 1 - PLow;
var
  Q, R: Double;
begin
  if U <= 0 then
    Result := -8.3 // about the quantile of 1e-16
  else if U >= 1 then
    Result := 8.3
  else if U < PLow then
    begin
      Q := Sqrt(-2 * Ln(U));
      Result := (((((C[0] * Q + C[1]) * Q + C[2]) * Q + C[3]) * Q + C[4]) * Q + C[5]) / ((((D[0] * Q + D[1]) * Q + D[2]) * Q + D[3]) * Q + 1);
    end
  else if U <= PHigh then
    begin
      Q := U - 0.5;
      R := Q * Q;
      Result := (((((A[0] * R + A[1]) * R + A[2]) * R + A[3]) * R + A[4]) * R + A[5]) * Q / (((((B[0] * R + B[1]) * R + B[2]) * R + B[3]) * R + B[4]) * R + 1);
    end
  else
    begin
      Q := Sqrt(-2 * Ln(1 - U));
      Result := -(((((C[0] * Q + C[1]) * Q + C[2]) * Q + C[3]) * Q + C[4]) * Q + C[5]) / ((((D[0] * Q + D[1]) * Q + D[2]) * Q + D[3]) * Q + 1);
    end;
end;

// ---------------------------------------------------------------------------
// Inverse CDFs
// ---------------------------------------------------------------------------

type
  TCDFFunc = reference to function(X: Double): Double;

function InvertCDFByBisection(CDF: TCDFFunc; U, Lo, Hi: Double): Double;
// CDF is non-decreasing; Lo and Hi bracket the answer (CDF(Lo) <= U <= CDF(Hi)).
var
  Mid: Double;
  i: integer;
begin
  for i := 1 to 200 do
    begin
      Mid := 0.5 * (Lo + Hi);
      if CDF(Mid) < U then
        Lo := Mid
      else
        Hi := Mid;
      if (Hi - Lo) <= 1E-13 * Max(1.0, Abs(Mid)) then
        Break;
    end;
  Result := 0.5 * (Lo + Hi);
end;

function InvGammaCDF(Shape, Scale, U: Double): Double;
// Bracket by doubling from the mean, then bisect
var
  Hi: Double;
begin
  Hi := Max(Shape, 1.0);
  while RegularizedGammaP(Shape, Hi) < U do
    Hi := Hi * 2;
  Result := Scale * InvertCDFByBisection(
    function(X: Double): Double
    begin
      Result := RegularizedGammaP(Shape, X);
    end, U, 0, Hi);
end;

function InvBetaCDF(A, B, U: Double): Double;
begin
  Result := InvertCDFByBisection(
    function(X: Double): Double
    begin
      Result := RegularizedBeta(X, A, B);
    end, U, 0, 1);
end;

function StudentTCDF(T, Nu: Double): Double;
var
  X, Tail: Double;
begin
  X := Nu / (Nu + T * T);
  Tail := 0.5 * RegularizedBeta(X, 0.5 * Nu, 0.5);
  if T >= 0 then
    Result := 1 - Tail
  else
    Result := Tail;
end;

function InvStudentTCDF(Nu, U: Double): Double;
var
  Hi: Double;
begin
  // symmetric: solve for U >= 0.5 and mirror
  if U < 0.5 then
    begin
      Result := -InvStudentTCDF(Nu, 1 - U);
      Exit;
    end;
  Hi := 1;
  while StudentTCDF(Hi, Nu) < U do
    Hi := Hi * 2;
  Result := InvertCDFByBisection(
    function(X: Double): Double
    begin
      Result := StudentTCDF(X, Nu);
    end, U, 0, Hi);
end;

// ---------------------------------------------------------------------------
// Discrete distributions: the probability of each value in turn, summed until the
// sample is reached. Poisson and Binomial count 0, 1, 2, ...; Discrete is the user's own
// list of values and probabilities (any scale: they are normalized), taken in the order
// given, so a group sample lands early in the list when U is low.
// ---------------------------------------------------------------------------

type
  TPmfWalker = record
    Kind: TDistKind;
    P: TDistParams;
    K: integer; // the index of the value just given
    Prob: Double; // its probability
    Total: Double; // Discrete: the sum of the probabilities
    Last: integer; // the last index there is (-1 when open-ended)
  end;

procedure PmfStart(var W: TPmfWalker; Kind: TDistKind; const P: TDistParams);
var
  i: integer;
begin
  W.Kind := Kind;
  W.P := P;
  W.K := 0;
  W.Last := -1;
  W.Total := 1;
  case Kind of
    dkPoisson:
      W.Prob := Exp(-P[0]);
    dkBinomial:
      begin
        W.Last := Round(P[0]);
        W.Prob := Power(1 - P[1], W.Last);
      end;
    dkDiscrete:
      begin
        W.Total := 0;
        i := 1;
        while i <= High(P) do
          begin
            W.Total := W.Total + P[i];
            Inc(i, 2);
          end;
        W.Last := Length(P) div 2 - 1;
        W.Prob := P[1] / W.Total;
      end;
  else
    W.Prob := 1;
    W.Last := 0;
  end;
end;

function PmfValue(const W: TPmfWalker): Double;
begin
  if W.Kind = dkDiscrete then
    Result := W.P[2 * W.K]
  else
    Result := W.K;
end;

function PmfNext(var W: TPmfWalker): boolean; // false when there is no next value
var
  N, Pr: Double;
begin
  Result := (W.Last < 0) or (W.K < W.Last);
  if not Result then
    Exit;
  case W.Kind of
    dkPoisson:
      W.Prob := W.Prob * W.P[0] / (W.K + 1);
    dkBinomial:
      begin
        N := W.P[0];
        Pr := W.P[1];
        if Pr >= 1 then
          W.Prob := 0 // all the mass is at N, reached by the walk's end
        else
          W.Prob := W.Prob * (N - W.K) / (W.K + 1) * Pr / (1 - Pr);
      end;
    dkDiscrete:
      W.Prob := W.P[2 * (W.K + 1) + 1] / W.Total;
  end;
  Inc(W.K);
end;

function DiscreteInverse(Kind: TDistKind; const P: TDistParams; U: Double): Double;
var
  W: TPmfWalker;
  Cum: Double;
begin
  if (Kind = dkBinomial) and (P[1] >= 1) then
    Exit(P[0]);
  PmfStart(W, Kind, P);
  Cum := W.Prob;
  while (Cum < U) and (W.K < 1000000) and PmfNext(W) do
    Cum := Cum + W.Prob;
  Result := PmfValue(W);
end;

function DiscreteCDF(Kind: TDistKind; const P: TDistParams; X: Double; Strict: boolean): Double;
var
  W: TPmfWalker;
  V: Double;
begin
  Result := 0;
  if Kind = dkBernoulli then
    begin
      if (X > 1) or ((X = 1) and not Strict) then
        Result := 1
      else if (X > 0) or ((X = 0) and not Strict) then
        Result := 1 - P[0];
      Exit;
    end;
  if (Kind = dkBinomial) and (P[1] >= 1) then
    begin
      if (X > P[0]) or ((X = P[0]) and not Strict) then
        Result := 1;
      Exit;
    end;
  PmfStart(W, Kind, P);
  repeat
    V := PmfValue(W);
    if (V < X) or ((V = X) and not Strict) then
      Result := Result + W.Prob
    else if Kind <> dkDiscrete then
      Break; // the counts only rise from here
  until (W.K >= 1000000) or (not PmfNext(W));
  if Result > 1 then
    Result := 1;
end;

function DistributionInverseCDF(Kind: TDistKind; const P: TDistParams; U: Double): Double;
var
  Range, Fc, Mu, Sigma2, Alpha, Beta: Double;
begin
  if U < UEpsilon then
    U := UEpsilon
  else if U > 1 - UEpsilon then
    U := 1 - UEpsilon;
  case Kind of
    dkNormal:
      Result := P[0] + P[1] * InvNormalCDF(U);
    dkLognormal:
      begin
        // P[0], P[1] are the mean and standard deviation of the lognormal variable
        Sigma2 := Ln(1 + Sqr(P[1] / P[0]));
        Mu := Ln(P[0]) - 0.5 * Sigma2;
        Result := Exp(Mu + Sqrt(Sigma2) * InvNormalCDF(U));
      end;
    dkUniform:
      Result := P[0] + U * (P[1] - P[0]);
    dkTriangular:
      begin
        Range := P[2] - P[0];
        Fc := (P[1] - P[0]) / Range;
        if U < Fc then
          Result := P[0] + Sqrt(U * Range * (P[1] - P[0]))
        else
          Result := P[2] - Sqrt((1 - U) * Range * (P[2] - P[1]));
      end;
    dkBetaPERT:
      begin
        // the classic PERT with lambda = 4: a Beta fitted to min / likeliest / max
        Range := P[2] - P[0];
        Alpha := 1 + 4 * (P[1] - P[0]) / Range;
        Beta := 1 + 4 * (P[2] - P[1]) / Range;
        Result := P[0] + Range * InvBetaCDF(Alpha, Beta, U);
      end;
    dkBeta:
      Result := InvBetaCDF(P[0], P[1], U);
    dkExponential:
      Result := -P[0] * Ln(1 - U);
    dkGamma:
      Result := InvGammaCDF(P[0], P[1], U);
    dkLogistic:
      Result := P[0] + P[1] * Ln(U / (1 - U));
    dkMaxExtreme:
      Result := P[0] - P[1] * Ln(-Ln(U));
    dkMinExtreme:
      Result := P[0] + P[1] * Ln(-Ln(1 - U));
    dkPareto:
      Result := P[0] / Power(1 - U, 1 / P[1]);
    dkStudentT:
      Result := P[0] + P[1] * InvStudentTCDF(P[2], U);
    dkWeibull:
      Result := P[1] * Power(-Ln(1 - U), 1 / P[0]);
    dkBernoulli:
      // 1 (yes) at the top of the range, so a high group sample means yes
      if U >= 1 - P[0] then
        Result := 1
      else
        Result := 0;
    dkPoisson, dkBinomial, dkDiscrete:
      Result := DiscreteInverse(Kind, P, U);
  else
    Result := NaN;
  end;
end;

function DistributionIsDiscrete(Kind: TDistKind): boolean;
begin
  Result := Kind in [dkBernoulli, dkPoisson, dkBinomial, dkDiscrete];
end;

function DistributionCDF(Kind: TDistKind; const P: TDistParams; X: Double; Strict: boolean): Double;
var
  Lo, Hi, Mid: Double;
  i: integer;
begin
  if DistributionIsDiscrete(Kind) then
    begin
      Result := DiscreteCDF(Kind, P, X, Strict);
      Exit;
    end;
  // the inverse CDF rises with U, so bisection on U finds where it crosses X
  Lo := 0;
  Hi := 1;
  for i := 1 to 60 do
    begin
      Mid := 0.5 * (Lo + Hi);
      if DistributionInverseCDF(Kind, P, Mid) < X then
        Lo := Mid
      else
        Hi := Mid;
    end;
  Result := 0.5 * (Lo + Hi);
end;

function DistributionMean(Kind: TDistKind; const P: TDistParams): Double;
var
  i: integer;
  Mu: Double;
begin
  case Kind of
    dkNormal, dkLognormal, dkLogistic: Result := P[0];
    dkUniform: Result := 0.5 * (P[0] + P[1]);
    dkTriangular: Result := (P[0] + P[1] + P[2]) / 3;
    dkBetaPERT: Result := (P[0] + 4 * P[1] + P[2]) / 6;
    dkBeta: Result := P[0] / (P[0] + P[1]);
    dkExponential: Result := P[0];
    dkGamma: Result := P[0] * P[1];
    dkMaxExtreme: Result := P[0] + P[1] * EulerGamma;
    dkMinExtreme: Result := P[0] - P[1] * EulerGamma;
    dkPareto:
      if P[1] > 1 then
        Result := P[1] * P[0] / (P[1] - 1)
      else
        Result := NaN;
    dkStudentT:
      if P[2] > 1 then
        Result := P[0]
      else
        Result := NaN;
    dkWeibull: Result := P[1] * Exp(LnGamma(1 + 1 / P[0]));
    dkBernoulli: Result := P[0];
    dkPoisson: Result := P[0];
    dkBinomial: Result := P[0] * P[1];
    dkDiscrete:
      begin
        Result := 0;
        Mu := 0;
        i := 1;
        while i <= High(P) do
          begin
            Result := Result + P[i - 1] * P[i];
            Mu := Mu + P[i];
            Inc(i, 2);
          end;
        if Mu > 0 then
          Result := Result / Mu
        else
          Result := NaN;
      end;
  else
    Result := NaN;
  end;
end;

// ---------------------------------------------------------------------------
// Hashing. Range and overflow checks are on in the LEAP build; the arithmetic
// here is meant to wrap, so they are switched off for this section only.
// ---------------------------------------------------------------------------

{$IFOPT Q+}{$DEFINE DIST_Q_WAS_ON}{$ENDIF}
{$IFOPT R+}{$DEFINE DIST_R_WAS_ON}{$ENDIF}
{$Q-}
{$R-}

const
  FNVPrime: UInt64 = UInt64(1099511628211);

function Hash64Combine(H: UInt64; V: UInt64): UInt64;
var
  i: integer;
begin
  Result := H;
  for i := 0 to 7 do
    begin
      Result := (Result xor (V and $FF)) * FNVPrime;
      V := V shr 8;
    end;
end;

function Hash64Str(H: UInt64; const S: string): UInt64;
var
  i: integer;
begin
  Result := H;
  for i := 1 to Length(S) do
    Result := Hash64Combine(Result, UInt64(Ord(S[i])));
  // the length too, so '' and a run of #0 differ
  Result := Hash64Combine(Result, UInt64(Length(S)));
end;

function Hash64ToUnit(H: UInt64): Double;
var
  Z: UInt64;
begin
  // splitmix64 finalizer spreads the FNV bits before taking the top 53
  Z := H;
  Z := (Z xor (Z shr 30)) * UInt64($BF58476D1CE4E5B9);
  Z := (Z xor (Z shr 27)) * UInt64($94D049BB133111EB);
  Z := Z xor (Z shr 31);
  Result := (Z shr 11) * (1.0 / 9007199254740992.0); // 2^-53, so Result < 1
  if Result <= 0 then
    Result := 1.0 / 9007199254740992.0;
end;

{$IFDEF DIST_Q_WAS_ON}{$Q+}{$ENDIF}
{$IFDEF DIST_R_WAS_ON}{$R+}{$ENDIF}

end.
