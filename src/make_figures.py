"""Build the README charts from the Superstore data.

Run:  python src/make_figures.py
Writes PNGs to outputs/figures/.
"""
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.dates
import matplotlib.pyplot as plt
import matplotlib.ticker as mtick
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
FIG = ROOT / "outputs" / "figures"
FIG.mkdir(parents=True, exist_ok=True)

# Palette: blue = profit, red = loss (diverging pair), grey text and grid
BLUE, RED = "#257de0", "#ec4647"
INK, INK_2, GRID = "#191919", "#666666", "#e6e6e6"
plt.rcParams.update({
    "font.family": "DejaVu Sans",
    "font.size": 10,
    "axes.edgecolor": GRID,
    "axes.labelcolor": INK_2,
    "axes.titlesize": 13,
    "axes.titleweight": "bold",
    "axes.titlecolor": INK,
    "axes.titlelocation": "left",
    "axes.spines.top": False,
    "axes.spines.right": False,
    "axes.grid": True,
    "axes.axisbelow": True,
    "grid.color": GRID,
    "grid.linewidth": 0.8,
    "xtick.color": INK_2,
    "ytick.color": INK_2,
    "figure.dpi": 150,
})
DOLLARS_K = mtick.FuncFormatter(lambda v, _: "$0" if v == 0 else (f"-${abs(v)/1e3:,.0f}K" if v < 0 else f"${v/1e3:,.0f}K"))


def load() -> pd.DataFrame:
    raw = pd.read_csv(ROOT / "data" / "raw" / "superstore.csv", low_memory=False)
    df = raw.dropna(subset=["Sales"]).copy()   # drop the appended Returns/People rows
    df["Order Date"] = pd.to_datetime(df["Order Date"], format="%m/%d/%Y")
    return df


def subtitle(ax, text: str) -> None:
    ax.text(0, 1.02, text, transform=ax.transAxes, color=INK_2, fontsize=9.5, va="bottom")


def save(fig, name: str) -> None:
    fig.tight_layout()
    fig.savefig(FIG / f"{name}.png", bbox_inches="tight", facecolor="white")
    plt.close(fig)


def profit_by_discount(df: pd.DataFrame) -> None:
    bands = pd.cut(df["Discount"], [-0.01, 0, 0.2, 0.49, 1], labels=["None", "1–20%", "21–49%", "50%+"])
    g = df.groupby(bands, observed=True).agg(profit=("Profit", "sum"), lines=("Sales", "size"))
    fig, ax = plt.subplots(figsize=(8, 4.2))
    colors = [BLUE if p >= 0 else RED for p in g["profit"]]
    bars = ax.bar(g.index.astype(str), g["profit"], color=colors, width=0.6)
    ax.axhline(0, color=INK_2, linewidth=0.8)
    ax.yaxis.set_major_formatter(DOLLARS_K)
    ax.grid(axis="x", visible=False)
    for bar, (p, n) in zip(bars, g[["profit", "lines"]].itertuples(index=False)):
        y = bar.get_height()
        ax.annotate(f"{'-' if p < 0 else ''}${abs(p)/1e3:,.0f}K\n{n:,} lines", (bar.get_x() + bar.get_width() / 2, y),
                    xytext=(0, 6 if y >= 0 else -6), textcoords="offset points",
                    ha="center", va="bottom" if y >= 0 else "top", color=INK, fontsize=9)
    ax.set_ylim(g["profit"].min() * 2.0, g["profit"].max() * 1.3)
    ax.set_xlabel("Discount on the order line")
    ax.set_title("Profit turns negative once discounts pass 20%", pad=22)
    subtitle(ax, "Total profit by discount band, Superstore 2015–2018")
    save(fig, "01_profit_by_discount")


def state_discount_vs_profit(df: pd.DataFrame) -> None:
    s = df.groupby("State").agg(discount=("Discount", "mean"), profit=("Profit", "sum"))
    fig, ax = plt.subplots(figsize=(8, 4.6))
    colors = [BLUE if p >= 0 else RED for p in s["profit"]]
    ax.scatter(s["discount"] * 100, s["profit"], s=42, c=colors, edgecolors="white", linewidths=1.5, zorder=3)
    ax.axhline(0, color=INK_2, linewidth=0.8)
    ax.yaxis.set_major_formatter(DOLLARS_K)
    ax.xaxis.set_major_formatter(mtick.PercentFormatter(decimals=0))
    labels = {"Texas": (8, -2), "Ohio": (-34, -4), "Pennsylvania": (8, -10), "Illinois": (8, 4),
              "California": (8, -2), "New York": (-62, -4), "Washington": (8, -4)}
    for state, (dx, dy) in labels.items():
        ax.annotate(state, (s.loc[state, "discount"] * 100, s.loc[state, "profit"]),
                    xytext=(dx, dy), textcoords="offset points", fontsize=9, color=INK)
    ax.set_xlabel("Average discount per order line")
    ax.set_ylabel("Total profit")
    ax.set_title("The states that lose money are the heaviest discounters", pad=22)
    subtitle(ax, "Each dot is one US state")
    save(fig, "02_state_discount_vs_profit")


def subcategory_profit(df: pd.DataFrame) -> None:
    sub = df.groupby("Sub-Category")["Profit"].sum().sort_values()
    fig, ax = plt.subplots(figsize=(8, 5.2))
    colors = [BLUE if p >= 0 else RED for p in sub]
    ax.barh(sub.index, sub.values, color=colors, height=0.65)
    ax.axvline(0, color=INK_2, linewidth=0.8)
    ax.xaxis.set_major_formatter(DOLLARS_K)
    ax.grid(axis="y", visible=False)
    for name in sub.index[:3]:
        v = sub[name]
        ax.annotate(f"-${abs(v)/1e3:,.1f}K", (v, name), xytext=(-4, 0), textcoords="offset points",
                    ha="right", va="center", fontsize=9, color=INK)
    ax.set_xlim(sub.min() * 1.9, sub.max() * 1.08)
    ax.set_title("Tables, Bookcases and Supplies lose money", pad=22)
    subtitle(ax, "Total profit by sub-category, 2015–2018")
    save(fig, "03_subcategory_profit")


def monthly_sales(df: pd.DataFrame) -> None:
    m = df.set_index("Order Date")["Sales"].resample("MS").sum()
    fig, ax = plt.subplots(figsize=(8, 3.8))
    ax.plot(m.index, m.values, color=BLUE, linewidth=2)
    ax.yaxis.set_major_formatter(DOLLARS_K)
    ax.set_ylim(0, m.max() * 1.15)
    peak = m.idxmax()
    ax.annotate(f"Peak: {peak:%b %Y}, ${m.max()/1e3:,.0f}K", (peak, m.max()), xytext=(-150, 4),
                textcoords="offset points", fontsize=9, color=INK)
    ax.xaxis.set_major_locator(matplotlib.dates.YearLocator())
    ax.xaxis.set_major_formatter(matplotlib.dates.DateFormatter("%Y"))
    ax.set_title("Sales trend upwards, with peaks in September and Nov–Dec", pad=22)
    subtitle(ax, "Monthly sales, Jan 2015 – Dec 2018")
    save(fig, "04_monthly_sales")


if __name__ == "__main__":
    data = load()
    profit_by_discount(data)
    state_discount_vs_profit(data)
    subcategory_profit(data)
    monthly_sales(data)
    print(f"Charts written to {FIG}")
