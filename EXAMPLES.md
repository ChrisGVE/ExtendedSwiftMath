# ExtendedSwiftMath Examples

## Square of sums
```LaTeX
(a_1 + a_2)^2 = a_1^2 + 2a_1a_2 + a_2^2
```

![Square Formula](img/square-light.png#gh-light-mode-only)
![Square Formula](img/square-dark.png#gh-dark-mode-only)

## Quadratic Formula 
```LaTeX
x = \frac{-b \pm \sqrt{b^2-4ac}}{2a}
```

![Quadratic Formula](img/quadratic-light.png#gh-light-mode-only)
![Quadratic Formula](img/quadratic-dark.png#gh-dark-mode-only)

## Standard Deviation
```LaTeX
\sigma = \sqrt{\frac{1}{N}\sum_{i=1}^N (x_i - \mu)^2}
```

![Standard Deviation](img/standard-light.png#gh-light-mode-only)
![Standard Deviation](img/standard-dark.png#gh-dark-mode-only)

## De Morgan's laws
```LaTeX
\neg(P\land Q) \iff (\neg P)\lor(\neg Q)
```

![De Morgan](img/demorgan-light.png#gh-light-mode-only)
![De Morgan](img/demorgan-dark.png#gh-dark-mode-only)

## Log Change of Base
```LaTeX
\log_b(x) = \frac{\log_a(x)}{\log_a(b)}
```

![Log Base Change](img/log-light.png#gh-light-mode-only)
![Log Base Change](img/log-dark.png#gh-dark-mode-only)

## Cosine addition
```LaTeX
\cos(\theta + \varphi) = \cos(\theta)\cos(\varphi) - \sin(\theta)\sin(\varphi)
```

![Cos Sum](img/trig-light.png#gh-light-mode-only)
![Cos Sum](img/trig-dark.png#gh-dark-mode-only)

## Limit e^k
```LaTeX
\lim_{x\to\infty}\left(1 + \frac{k}{x}\right)^x = e^k
```

![Limit](img/limit-light.png#gh-light-mode-only)
![Limit](img/limit-dark.png#gh-dark-mode-only)

## Calculus
```LaTeX
f(x) = \int\limits_{-\infty}^\infty\hat f(\xi)\,e^{2 \pi i \xi x}\,\mathrm{d}\xi
```

![Calculus](img/calculus-light.png#gh-light-mode-only)
![Calculus](img/calculus-dark.png#gh-dark-mode-only)

## Stirling Numbers of the Second Kind
```LaTeX
{n \brace k} = \frac{1}{k!}\sum_{j=0}^k (-1)^{k-j}\binom{k}{j}(k-j)^n
```

![Stirling Numbers](img/stirling-light.png#gh-light-mode-only)
![Stirling Numbers](img/stirling-dark.png#gh-dark-mode-only)

## Gaussian Integral
```LaTeX
\int_{-\infty}^{\infty} \! e^{-x^2} dx = \sqrt{\pi}
```

![Gauss Integral](img/gaussintegral-light.png#gh-light-mode-only)
![Gauss Integral](img/gaussintegral-dark.png#gh-dark-mode-only)

## Arithmetic mean, geometric mean inequality
```LaTeX
\frac{1}{n}\sum_{i=1}^{n}x_i \geq \sqrt[n]{\prod_{i=1}^{n}x_i}
```

![AM-GM](img/amgm-light.png#gh-light-mode-only)
![AM-GM](img/amgm-dark.png#gh-dark-mode-only)

## Cauchy-Schwarz inequality
```LaTeX
\left(\sum_{k=1}^n a_k b_k \right)^2 \le \left(\sum_{k=1}^n a_k^2\right)\left(\sum_{k=1}^n b_k^2\right)
```

![Cauchy Schwarz](img/cauchyschwarz-light.png#gh-light-mode-only)
![Cauchy Schwarz](img/cauchyschwarz-dark.png#gh-dark-mode-only)

## Cauchy integral formula
```LaTeX
f^{(n)}(z_0) = \frac{n!}{2\pi i}\oint_\gamma\frac{f(z)}{(z-z_0)^{n+1}}dz
```

![Cauchy Integral](img/cauchyintegral-light.png#gh-light-mode-only)
![Cauchy Integral](img/cauchyintegral-dark.png#gh-dark-mode-only)

## Schroedinger's Equation
```LaTeX
i\hbar\frac{\partial}{\partial t}\mathbf\Psi(\mathbf{x},t) = -\frac{\hbar}{2m}\nabla^2\mathbf\Psi(\mathbf{x},t)
+ V(\mathbf{x})\mathbf\Psi(\mathbf{x},t)
```

![Schroedinger](img/schroedinger-light.png#gh-light-mode-only)
![Schroedinger](img/schroedinger-dark.png#gh-dark-mode-only)

## Lorentz Equations
Use the `gather` or `displaylines` environments to center multiple
equations.
```LaTeX
\begin{gather}
\dot{x} = \sigma(y-x) \\
\dot{y} = \rho x - y - xz \\
\dot{z} = -\beta z + xy"
\end{gather}
```

![Lorentz](img/lorentz-light.png#gh-light-mode-only)
![Lorentz](img/lorentz-dark.png#gh-dark-mode-only)

## Cross product
```LaTeX
\vec \bf V_1 \times \vec \bf V_2 =  \begin{vmatrix}
\hat \imath &\hat \jmath &\hat k \\
\frac{\partial X}{\partial u} & \frac{\partial Y}{\partial u} & 0 \\
\frac{\partial X}{\partial v} & \frac{\partial Y}{\partial v} & 0
\end{vmatrix}
```

![Cross Product](img/cross-light.png#gh-light-mode-only)
![Cross Product](img/cross-dark.png#gh-dark-mode-only)

## Maxwell's Equations
Use the `aligned`, `eqalign` or `split` environments to align
multiple equations.
```LaTeX
\begin{eqalign}
\nabla \cdot \vec{\bf E} & = \frac {\rho} {\varepsilon_0} \\
\nabla \cdot \vec{\bf B} & = 0 \\
\nabla \times \vec{\bf E} &= - \frac{\partial\vec{\bf B}}{\partial t} \\
\nabla \times \vec{\bf B} & = \mu_0\vec{\bf J} + \mu_0\varepsilon_0 \frac{\partial\vec{\bf E}}{\partial t}
\end{eqalign}
```

![Maxwell's Equations](img/maxwell-light.png#gh-light-mode-only)
![Maxwell's Equations](img/maxwell-dark.png#gh-dark-mode-only)

## Equations in three columns
Use `eqnarray` or `eqnarray*` to put the relations in a column of their own.
Equations are not numbered, so both look the same, and `\nonumber` and `\label{...}` have no effect.
A distance after `\\`, as in `\\[2pt]` or `\\[-0.5em]`, is added between the rows of all environments. `\\*` is the same as `\\`.
`\lefteqn` lets a long left side run over the columns next to it. It does not
count for the width of the formula, so a later row should be at least as wide.
```LaTeX
\begin{eqnarray}
\lefteqn{(a+b)^3} \\
& = & (a+b)(a^2+2ab+b^2) \\
& = & a^3+3a^2b+3ab^2+b^3
\end{eqnarray}
```

## Matrix multiplication
Supported matrix environments: `matrix`, `pmatrix`, `bmatrix`, `Bmatrix`,
`vmatrix`, `Vmatrix`. With an asterisk they have an option for the alignment
of the columns: `\begin{pmatrix*}[r]`, or `[l]` or `[c]`.
```LaTeX
\begin{pmatrix}
a & b\\ c & d
\end{pmatrix}
\begin{pmatrix}
\alpha & \beta \\ \gamma & \delta
\end{pmatrix} = 
\begin{pmatrix}
a\alpha + b\gamma & a\beta + b \delta \\
c\alpha + d\gamma & c\beta + d \delta 
\end{pmatrix}
```

![Matrix Multiplication](img/matrixmult-light.png#gh-light-mode-only)
![Matrix Multiplication](img/matrixmult-dark.png#gh-dark-mode-only)

## Cases
```LaTeX
f(x) = \begin{cases}
\frac{e^x}{2} & x \geq 0 \\
1 & x < 0
\end{cases}
```

![Cases](img/cases-light.png#gh-light-mode-only)
![Cases](img/cases-dark.png#gh-dark-mode-only)

## Splitting long equations
```LaTeX
\frak Q(\lambda,\hat{\lambda}) =
-\frac{1}{2} \mathbb P(O \mid \lambda ) \sum_s \sum_m \sum_t \gamma_m^{(s)} (t) +\\
\quad \left( \log(2 \pi ) + \log \left| \cal C_m^{(s)} \right| +
\left( o_t - \hat{\mu}_m^{(s)} \right) ^T \cal C_m^{(s)-1} \right) 
```

![Long equation](img/long-light.png#gh-light-mode-only)
![Long equation](img/long-dark.png#gh-dark-mode-only)

## Dirac Notation (Quantum Mechanics)
```LaTeX
\bra{\psi} \ket{\phi} = \braket{\psi}{\phi}
```

![Dirac Notation](img/dirac-light.png#gh-light-mode-only)
![Dirac Notation](img/dirac-dark.png#gh-dark-mode-only)

The `\bra`, `\ket`, and `\braket` commands create proper quantum mechanical notation with angle brackets.

`\braket{a|b}` gives the same result as `\braket{a}{b}`, and `\braket{a}` means `\braket{a}{a}`. The bars inside `\Braket` also grow with the content.

## Physics Package
```LaTeX
\pdv[2]{\psi}{x} + \pdv{f}{x}{y} = \abs{\va{E}} \norm{\vu{n}}
```

These commands follow the LaTeX `physics` package:

| Command | Result |
| --- | --- |
| `\abs{x}`, `\norm{x}` | Absolute value and norm. The delimiters grow with the content; `\abs*` and `\norm*` keep their normal size |
| `\vb{x}`, `\va{x}`, `\vu{x}` | Bold vector, bold vector with an arrow, unit vector with a hat. `\vb*`, `\va*` and `\vu*` use bold italic |
| `\dv{x}`, `\dv{f}{x}`, `\dv[n]{f}{x}` | Derivative, with an optional order |
| `\pdv{x}`, `\pdv{f}{x}`, `\pdv[n]{f}{x}`, `\pdv{f}{x}{y}` | Partial derivative; the last form is the mixed second derivative |
| `\dv*{f}{x}`, `\pdv*{f}{x}` | The same on one line, with a slash |

## AMS Symbols
```LaTeX
A \twoheadrightarrow B \quad a \lesssim b \quad x \triangleq y \quad \therefore\ \blacksquare
```

All symbols of the LaTeX `amssymb` package are available: arrows and harpoons (`\rightleftarrows`, `\upharpoonright`, `\circlearrowleft`), relations (`\lessgtr`, `\preccurlyeq`, `\Vdash`, `\trianglelefteq`) and their negations, binary operators (`\Cup`, `\leftthreetimes`), and shapes (`\bigstar`, `\lozenge`, `\blacktriangle`). A symbol that the selected math font does not contain is drawn from a system font.

## Brackets and Derivatives
```LaTeX
\pd{u}{t} = \br{\br{x-a}^2 + \br{y-b}^2}^{\frac{1}{2}} \pd{u}{x,x,y}
```

`\br`, `\od` and `\pd` follow the LaTeX `bropd` package:

| Command | Result |
| --- | --- |
| `\br{x}` | Brackets that grow with the content. Around other `\br`, they change from `( )` to `[ ]` and `\{ \}` |
| `\od{y}{x}`, `\od[n]{y}{x}` | Derivative, with an optional order |
| `\pd{u}{x}`, `\pd[n]{u}{x}` | Partial derivative, with an optional order |
| `\pd{u}{x,x,t}` | Partial derivative by several variables. The orders are counted |
| `\pd{}{x}{a+b}` | Partial derivative in front of brackets |
| `\odd{y}{x}{n}`, `\pdd{u}{x}{y}` | The same as `\od[n]{y}{x}` and `\pd{u}{x,y}`. They are not part of the package |

## Chemical Formulas
```LaTeX
\ce{SO4^2- + Ba^2+ -> BaSO4 v}
\ce{Zn^2+ <=>[+ 2OH-][+ 2H+] Zn(OH)2 v}
```

`\ce` follows the LaTeX `mhchem` package. Its [manual](https://mhchem.github.io/MathJax-mhchem/) describes the whole notation:

| Notation | Meaning |
| --- | --- |
| `H2O`, `CrO4^2-`, `[AgCl2]-` | Numbers of atoms and charges |
| `2 H2O`, `1/2 H2O`, `x Na` | Amounts |
| `^{227}_{90}Th+` | Isotopes |
| `->`, `<-`, `<->`, `<=>`, `<=>>`, `<<=>`, `<-->` | Reaction arrows. `->[above][below]` adds labels, which are formulas as well |
| `C6H5-CHO`, `A=B`, `A#B`, `\bond{~-}`, `\bond{...}` | Bonds |
| `H2(aq)`, `BaSO4 v`, `NH3 ^` | State of aggregation, precipitate and gas |
| `KCr(SO4)2*12H2O` | Addition compounds |
| `{text}`, `$x$` | Upright text and math inside a formula |

A formula breaks across lines like any other expression when `preferredMaxLayoutWidth` is set.

## Units
```LaTeX
\pu{1.2e3 kJ mol-1} \quad \pu{75.3 J//mol K} \quad \pu{25 °C}
\ce{A ->[\pu{25 °C}][\pu{100 kPa}] B}
```

`\pu` of the `mhchem` package writes a number and its units:

| Notation | Meaning |
| --- | --- |
| `12345.6789 kg` | Digits in groups of three |
| `1.2e3`, `1.2E3`, `1.2x10^3` | Powers of ten, with a dot or a cross |
| `10-20 m`, `5 +- 0.1 V`, `1.234(5) g` | Ranges and uncertainties |
| `mm2`, `mol-1`, `m^{-1}` | Exponents |
| `J s`, `J*s`, `kg.m2` | Products, with a space or a dot |
| `kJ/mol`, `kJ//mol` | Quotients, with a slash or as a fraction |
| `°C`, `^oC`, `\mu m`, `\Omega` | Symbols |

When `preferredMaxLayoutWidth` is set, a line does not break inside a quantity. In `\pu{1 km = 1000 m}`, it can break after the `=`.

## Numbers and Quantities
```LaTeX
\num{12345.678(9)e-3} \quad \unit{\kilo\gram\metre\per\square\second} \quad \qty{20}{\degreeCelsius}
\ang{1;2;3} \quad \qtyrange{1}{5}{\metre} \quad \complexnum{1+2i}
```

These commands follow the LaTeX `siunitx` package. Its [manual](https://ctan.org/pkg/siunitx) describes them and their options:

| Command | Result |
| --- | --- |
| `\num{1.23(4)e5}` | Number with digits in groups of three, an uncertainty and a power of ten |
| `\unit{\kilo\metre\per\second}`, `\unit{km/s}` | Unit, with the names or the symbols |
| `\qty{1.5}{\metre}` | Number and unit |
| `\ang{12.3}`, `\ang{1;2;3}` | Angle in degrees, or in degrees, minutes and seconds |
| `\duration{1;2;3}` | Time in hours, minutes and seconds |
| `\numlist{1;2;3}`, `\qtylist{1;2;3}{\metre}` | List |
| `\numproduct{2 x 3}`, `\qtyproduct{2 x 3}{\metre}` | Product |
| `\numrange{1}{5}`, `\qtyrange{1}{5}{\metre}` | Range |
| `\complexnum{1+2i}`, `\complexnum{1:30}`, `\complexqty{1+2i}{\ohm}` | Complex number, also with an angle |
| `\si`, `\SI`, `\SIlist`, `\SIrange` | The commands of version 2 |

Units and prefixes have a meaning only as the argument for a unit. Options change the result of one command, or of the rest of the formula:

```LaTeX
\num[round-mode=places, round-precision=2]{1.23456} \quad \qty[per-mode=symbol]{1}{\metre\per\second}
\sisetup{output-decimal-marker={,}} \num{1.5} \quad \DeclareSIUnit\foo{fo} \qty{3}{\kilo\foo}
```

`\DeclareSIPrefix`, `\DeclareSIPower` and `\DeclareSIQualifier` declare the other parts of a unit. To have the settings in every formula, load the package with a [preamble](README.md#packages).

Options for fonts, colors, text and tables have no effect. An option that is unknown, or that would change a number or a unit in a way that is not supported, is an error.

When `preferredMaxLayoutWidth` is set, a line never breaks inside a number, a unit or a quantity. Lists, ranges and products can break after each separator. With the option `allow-quantity-breaks`, a line can also break between a number and its unit. A quantity that is wider than the line starts on a new line and is drawn completely. In LaTeX, a line can also break after the × of a power of ten, after the sign in a complex number, and after the ± in front of an uncertainty. Here these parts stay together, whatever the value of `allow-uncertainty-breaks` is.

`display-per-mode` and `inline-per-mode` follow the style that TeX uses at each place: a unit in an exponent, a fraction or a matrix takes the second one. A formula without delimiters counts as display style, also in a label whose `labelMode` is `.text`, so write `$...$` there.

The output differs from the package on purpose where the package gets a result wrong, for example when it loses the unit or the comparator of a complex number. An imaginary part with a separate uncertainty is also always in brackets, as in `(4.5 \pm 0.6)\mathrm{i}`, unless `bracket-ambiguous-numbers` is `false`.

## Custom Operators
```LaTeX
\operatorname{argmax}_{x \in \mathbb{R}} f(x) = \operatorname*{lim}_{n \to \infty} a_n
```

![Custom Operators](img/operatorname-light.png#gh-light-mode-only)
![Custom Operators](img/operatorname-dark.png#gh-dark-mode-only)

Use `\operatorname{name}` for inline operators and `\operatorname*{name}` for operators with limits displayed above/below.

## Manual Delimiter Sizing
```LaTeX
\Bigg( \bigg( \Big( \big( x \big) \Big) \bigg) \Bigg)
```

![Delimiter Sizing](img/delimiter-light.png#gh-light-mode-only)
![Delimiter Sizing](img/delimiter-dark.png#gh-dark-mode-only)

Control delimiter sizes explicitly with `\big`, `\Big`, `\bigg`, and `\Bigg` (plus `l`, `r`, `m` variants).

## Bold Greek Symbols
```LaTeX
\boldsymbol{\alpha} + \boldsymbol{\beta} = \boldsymbol{\gamma}
```

![Bold Greek](img/boldsymbol-light.png#gh-light-mode-only)
![Bold Greek](img/boldsymbol-dark.png#gh-dark-mode-only)

Use `\boldsymbol` for bold Greek letters (unlike `\mathbf` which only works for Latin letters).

## Additional Trigonometric Functions
```LaTeX
\arcsinh x + \arccosh y = \arctanh z
```

![Trig Functions](img/trighyp-light.png#gh-light-mode-only)
![Trig Functions](img/trighyp-dark.png#gh-dark-mode-only)

Includes inverse hyperbolic functions: `\arcsinh`, `\arccosh`, `\arctanh`, `\arccoth`, `\arcsech`, `\arccsch`, and inverse trig: `\arccot`, `\arcsec`, `\arccsc`, plus `\sech`, `\csch`.
