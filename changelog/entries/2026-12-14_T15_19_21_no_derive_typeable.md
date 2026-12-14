---
issues: []
prs: [177]

---

# FIXED
Typeable was derived in many placed, despite being derived automatically.
This resulted in warnings in GHC 9.14.
These instances have now been removed from all code and documentation.
