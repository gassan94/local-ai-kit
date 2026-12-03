import unittest

from shop.cart import Cart
from shop.pricing import line_price


class TestPricing(unittest.TestCase):
    def test_no_discount_below_threshold(self):
        self.assertEqual(line_price(2.00, 9), 18.00)

    def test_bulk_discount_at_threshold(self):
        # 10 units is "10 or more", so the 10% discount applies
        self.assertEqual(line_price(2.00, 10), 18.00)

    def test_negative_qty(self):
        with self.assertRaises(ValueError):
            line_price(1.0, -1)


class TestCart(unittest.TestCase):
    def test_total_combines_lines(self):
        c = Cart()
        c.add("apple", 0.50, 4)
        c.add("pen", 1.00, 12)   # bulk: 12 * 1.00 * 0.9 = 10.80
        self.assertEqual(c.total(), 12.80)

    def test_add_same_item_twice(self):
        c = Cart()
        c.add("pen", 1.00, 5)
        c.add("pen", 1.00, 5)    # 10 pens total -> bulk discount
        self.assertEqual(c.total(), 9.00)
