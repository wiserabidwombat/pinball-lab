import itertools
import nl_kit as K
from nta_floors3_checks import fan, gaps
import nta_room_break as BR
P = K.kit_parts(BR.EXITS); P.update(BR.room_parts())
print("== gaps"); gaps(P, BR.JOINED, ("stairs", "cooler", "cabinet"))
print("L", fan(P, "L")); print("R", fan(P, "R"))
