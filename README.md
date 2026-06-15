# MT5 AutoEA — код repo

MetaTrader 5 дээр **цэвэр MQL5 (self-contained)** ажилладаг, бүрэн автомат,
**олон symbol × олон стратеги** систематикаар турших Expert Advisor.

> ⚠️ Энэ нь `MT5_bot` (хуучин hybrid Python+MQL5 төсөл) -**оос бүрэн тусдаа**.

## Баримт бичиг (docs)
Бүх дизайн, төлөвлөгөө, research log нь **Obsidian Vault**-д:
`C:\Users\Acer\Documents\Obsidian Vault\01-Projects\MT5-AutoEA\`

- `README.md` — төслийн тойм, статус
- `01-Architecture.md` — modular MQL5 дизайн (энэ repo-гийн бүтэц)
- `02-Setup.md` — орчин бэлдэх
- `03-Strategy-Research.md` — MT5 ST optimization workflow
- `04-Risk-Management.md` — risk дүрэм
- `05-Roadmap.md` — phase plan
- `Strategies/` — стратегийн каталог

## Бүтэц
```
MT5_AutoEA/
├── MQL5/
│   ├── Experts/AutoEA.mq5         # үндсэн EA
│   └── Include/                   # модулиуд (.mqh)
│       └── strategies/            # strategy module-ууд
├── presets/                       # MT5 ST optimization .set
├── reports/                       # ST тайлан (gitignored)
├── scripts/                       # туслах script
└── CLAUDE.md                      # код дээр ажиллах заавар
```

## MT5-тай холболт (compile хийхэд)
Код нь MT5-ийн data folder дотор байх ёстой. **Junction** ашигласан (admin шаардахгүй):
```
MT5 ...\MQL5\Experts\AutoEA  →  <repo>\MQL5\Experts
MT5 ...\MQL5\Include\AutoEA  →  <repo>\MQL5\Include
```
MetaEditor дотор `AutoEA.mq5` нээж **F7** дарж compile. Include: `#include <AutoEA/...>`.

## Статус
**8 strategy + ensemble; GOLD# дээр 40-аргын ранжуулсан судалгаа дууссан.** Core framework
(7 модуль) + 8 strategy (Trend/MeanRev/Breakout/MACD/Stoch/Keltner/RSI-MA/CCI) + ensemble
(StrategyManager PORTFOLIO/VOTE) + бүрэн автомат MT5 ST harness (`scripts/`), бүгд **0/0**.
40 арга (8 single + 28 хос + тусгай combo)-г GOLD# дээр train/val/2025-holdout-аар үнэлэв:
**ALL-vote2 (8 аргын зөвшилцөл) тэргүүлэв** — 2025 holdout PF **1.79**, net +14,606, DD 13%, Sharpe 2.5.
Хослолууд дан аргуудаас давамгайлав. Backtest зөвхөн MT5; **2025 = битүүмжилсэн holdout**.
Дэлгэрэнгүй: vault `Logs/backtest/2026-06-03-gold-40-methods.md`. Дараа нь Phase 4 forward demo.
