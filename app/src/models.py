from dataclasses import asdict, dataclass
from typing import Dict, Optional


@dataclass(frozen=True)
class Product:
    id: int
    name: str
    price: float
    stock: int

    def to_dict(self) -> dict:
        return asdict(self)


PRODUCTS: Dict[int, Product] = {
    p.id: p
    for p in (
        Product(id=1, name="Widget A", price=9.99, stock=100),
        Product(id=2, name="Gadget B", price=24.99, stock=50),
        Product(id=3, name="Doohickey C", price=4.99, stock=200),
    )
}


def find_product(product_id: int) -> Optional[Product]:
    return PRODUCTS.get(product_id)
