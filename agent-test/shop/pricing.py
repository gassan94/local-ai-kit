"""Pricing rules."""

BULK_THRESHOLD = 10      # buying this many or more of one item...
BULK_DISCOUNT = 0.10     # ...gives this discount on that line


def line_price(unit_price: float, qty: int) -> float:
    """Price for `qty` units of one item, with the bulk discount applied."""
    if qty < 0:
        raise ValueError("qty must be >= 0")
    price = unit_price * qty
    if qty > BULK_THRESHOLD:
        price *= 1 - BULK_DISCOUNT
    return round(price, 2)
