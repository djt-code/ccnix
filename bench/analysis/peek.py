"""A report dataset's fuel, per 500 blocks and profile: where it went (digging, walks by reason), the tank.
python peek.py <report json with rows>"""
import json,sys
d=json.load(open(sys.argv[1]))["rows"]
for prof in ("far","lean"):
    print(prof)
    rows=[r for r in d if r["profile"]==prof]
    S={}
    for r in rows:
        k=r["z0"]//500*500
        s=S.setdefault(k,{})
        for f in ("fuel_total","fuel_face","fuel_sideways","fuel_vertical","fuel_trip_valuables","fuel_trip_bulk","fuel_trip_fuel","fuel_trip_other","valuables","coal","trips_start","trips_home_bulk","spurs_bulk","bulk_blocks","shelled_length","shell_chunks","low_fuel"):
            s[f]=s.get(f,0)+(r[f] or 0)
        s["cum"]=r["cum_per_1000_fuel"]; s["tank"]=r["tank_min"]
    print(" z0   fuel   face  side  vert  tripV  tripB tripF other  val  per1k cum  coal  startT homeB spurB shell")
    for k,s in sorted(S.items()):
        print(f"{k:5} {s['fuel_total']:7} {s['fuel_face']:5} {s['fuel_sideways']:5} {s['fuel_vertical']:5} {s['fuel_trip_valuables']:6} {s['fuel_trip_bulk']:6} {s['fuel_trip_fuel']:5} {s['fuel_trip_other']:5} {s['valuables']:5} {s['valuables']*1000/max(1,s['fuel_total']):5.0f} {s['cum']:5} {s['coal']:5} {s['trips_start']:4} {s['trips_home_bulk']:5} {s['spurs_bulk']:4} {s['shelled_length']:5}")
