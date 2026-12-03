"""A shopping cart."""
from shop.pricing import line_price


class Cart:
    def __init__(self):
        self.items: dict[str, tuple[float, int]] = {}

    def add(self, name: str, unit_price: float, qty: int = 1) -> None:
        price, old_qty = self.items.get(name, (unit_price, 0))
        self.items[name] = (price, old_qty + qty)

    def total(self) -> float:
        return round(sum(line_price(p, q) for p, q in self.items.values()), 2)
