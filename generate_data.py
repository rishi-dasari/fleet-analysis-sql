"""
Fleet Operations Data Generator
Simulates a mid-size logistics/airline ground fleet with realistic patterns:
- Reactive maintenance spikes, seasonal fuel costs, driver performance variance,
  dispatch delays, vehicle downtime — matching real operational analytics work.
"""

import sqlite3
import pandas as pd
import numpy as np
from datetime import datetime, timedelta
import random
import os

random.seed(42)
np.random.seed(42)

# Save everything relative to wherever this script lives
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
DB_PATH    = os.path.join(SCRIPT_DIR, "fleet_operations.db")

# ── CONFIG ──────────────────────────────────────────────────────────────────
REGIONS       = ["North", "South", "East", "West", "Central"]
VEHICLE_TYPES = ["Heavy Truck", "Cargo Van", "Utility Vehicle", "Bus", "Pickup"]
MAKES         = {
    "Heavy Truck":     ["Freightliner", "Kenworth", "Peterbilt", "Mack"],
    "Cargo Van":       ["Ford Transit", "Mercedes Sprinter", "RAM ProMaster"],
    "Utility Vehicle": ["Ford F-250", "Chevrolet Silverado", "RAM 1500"],
    "Bus":             ["Blue Bird", "IC Bus", "Thomas Built"],
    "Pickup":          ["Ford F-150", "Toyota Tacoma", "Chevrolet Colorado"],
}
MAINTENANCE_TYPES = [
    "Preventive Oil Change", "Tire Rotation", "Brake Inspection",
    "Engine Repair", "Transmission Service", "Electrical Fault",
    "AC/Heating Repair", "Suspension Repair", "DOT Inspection",
    "Emergency Breakdown", "Battery Replacement", "Coolant Service",
]
REACTIVE = ["Engine Repair", "Electrical Fault", "Emergency Breakdown",
            "Suspension Repair", "Transmission Service"]
DISPATCH_PURPOSES = ["Cargo Delivery", "Personnel Transport", "Equipment Haul",
                     "Service Run", "Airport Transfer", "Supply Pickup"]

START_DATE = datetime(2023, 1, 1)
END_DATE   = datetime(2024, 12, 31)
N_VEHICLES = 200
N_DRIVERS  = 160

# ── HELPERS ─────────────────────────────────────────────────────────────────
def rand_date(start=START_DATE, end=END_DATE):
    delta = (end - start).days
    return start + timedelta(days=random.randint(0, delta))

def date_range_list(start=START_DATE, end=END_DATE):
    return [start + timedelta(days=i) for i in range((end - start).days + 1)]

# ── 1. VEHICLES ──────────────────────────────────────────────────────────────
def build_vehicles():
    rows = []
    for vid in range(1, N_VEHICLES + 1):
        vtype  = random.choice(VEHICLE_TYPES)
        make   = random.choice(MAKES[vtype])
        year   = random.randint(2015, 2023)
        region = random.choice(REGIONS)
        odo    = random.randint(20_000, 250_000)
        status = random.choices(
            ["Active", "In Maintenance", "Retired"],
            weights=[0.80, 0.15, 0.05]
        )[0]
        rows.append({
            "vehicle_id":       vid,
            "vin":              f"VIN{vid:05d}",
            "make_model":       make,
            "vehicle_type":     vtype,
            "year":             year,
            "region":           region,
            "current_odometer": odo,
            "status":           status,
            "acquisition_date": (START_DATE - timedelta(days=random.randint(365, 365*8))).date(),
            "acquisition_cost": round(random.uniform(25_000, 180_000), 2),
        })
    return pd.DataFrame(rows)

# ── 2. DRIVERS ───────────────────────────────────────────────────────────────
FIRST = ["James","Maria","David","Linda","Robert","Patricia","Michael","Jennifer",
         "William","Elizabeth","Richard","Susan","Joseph","Jessica","Charles","Sarah"]
LAST  = ["Smith","Johnson","Williams","Brown","Jones","Garcia","Miller","Davis",
         "Wilson","Moore","Taylor","Anderson","Thomas","Jackson","White","Harris"]

def build_drivers():
    rows = []
    for did in range(1, N_DRIVERS + 1):
        rows.append({
            "driver_id":    did,
            "driver_name":  f"{random.choice(FIRST)} {random.choice(LAST)}",
            "license_class": random.choices(["CDL-A","CDL-B","Class C"], weights=[0.4,0.3,0.3])[0],
            "region":       random.choice(REGIONS),
            "hire_date":    (START_DATE - timedelta(days=random.randint(30, 365*10))).date(),
            "safety_score": round(random.gauss(82, 12), 1),   # out of 100
            "status":       random.choices(["Active","On Leave","Terminated"], weights=[0.88,0.07,0.05])[0],
        })
    return pd.DataFrame(rows)

# ── 3. MAINTENANCE LOGS ───────────────────────────────────────────────────────
def build_maintenance(vehicles_df):
    rows = []
    mid = 1
    for _, v in vehicles_df.iterrows():
        # older / high-mileage vehicles get more events
        age_factor = (2024 - v["year"]) / 9
        n_events   = int(random.gauss(18, 6) * (1 + age_factor))
        n_events   = max(3, n_events)
        for _ in range(n_events):
            mtype    = random.choice(MAINTENANCE_TYPES)
            is_react = mtype in REACTIVE
            # reactive costs more
            if mtype == "Emergency Breakdown":
                cost = round(random.uniform(800, 6000), 2)
            elif is_react:
                cost = round(random.uniform(400, 3500), 2)
            else:
                cost = round(random.uniform(80, 600), 2)
            svc_date  = rand_date()
            rows.append({
                "maintenance_id":   mid,
                "vehicle_id":       v["vehicle_id"],
                "maintenance_type": mtype,
                "is_reactive":      int(is_react),
                "service_date":     svc_date.date(),
                "cost":             cost,
                "downtime_hours":   round(random.uniform(1, 72) if is_react else random.uniform(0.5, 8), 1),
                "vendor":           random.choice(["FleetCare Pro","QuickLube Co","TruckMed","AutoServ","RoadReady"]),
                "odometer_at_service": v["current_odometer"] - random.randint(0, 50_000),
                "technician_notes": random.choice([
                    "Completed per schedule", "Urgent: found additional wear",
                    "Parts on backorder – delay", "Resolved sensor fault",
                    "Recommended follow-up in 30 days", ""
                ]),
            })
            mid += 1
    return pd.DataFrame(rows)

# ── 4. FUEL LOGS ──────────────────────────────────────────────────────────────
def build_fuel(vehicles_df):
    rows = []
    fid = 1
    # Simulate weekly fuel fills per active vehicle
    active_vids = vehicles_df[vehicles_df["status"] == "Active"]["vehicle_id"].tolist()
    for vid in active_vids:
        vtype = vehicles_df.loc[vehicles_df["vehicle_id"]==vid, "vehicle_type"].values[0]
        region = vehicles_df.loc[vehicles_df["vehicle_id"]==vid, "region"].values[0]
        # tank size proxy
        tank = {"Heavy Truck":150,"Cargo Van":70,"Utility Vehicle":90,"Bus":120,"Pickup":60}[vtype]
        n_fills = random.randint(30, 90)   # fills over 2 years
        for _ in range(n_fills):
            fill_date = rand_date()
            # seasonal price variation
            month = fill_date.month
            base_price = 3.80 + 0.4*np.sin((month-4)*np.pi/6)  # peak summer
            price_per_gallon = round(base_price + random.gauss(0, 0.15), 3)
            gallons = round(random.uniform(tank*0.3, tank*0.9), 2)
            rows.append({
                "fuel_id":         fid,
                "vehicle_id":      vid,
                "fill_date":       fill_date.date(),
                "gallons":         gallons,
                "price_per_gallon":price_per_gallon,
                "total_cost":      round(gallons * price_per_gallon, 2),
                "fuel_type":       random.choices(["Diesel","Gasoline","CNG"], weights=[0.5,0.4,0.1])[0],
                "station_region":  region,
                "odometer":        random.randint(10_000, 250_000),
            })
            fid += 1
    return pd.DataFrame(rows)

# ── 5. DISPATCH / TRIPS ───────────────────────────────────────────────────────
def build_trips(vehicles_df, drivers_df):
    rows = []
    tid = 1
    active_vids   = vehicles_df[vehicles_df["status"]=="Active"]["vehicle_id"].tolist()
    active_drivers= drivers_df[drivers_df["status"]=="Active"]["driver_id"].tolist()
    for vid in active_vids:
        n_trips = random.randint(40, 150)
        for _ in range(n_trips):
            dep = rand_date()
            dur_hrs = round(random.uniform(0.5, 12), 2)
            arr = dep + timedelta(hours=dur_hrs)
            planned_dur = dur_hrs * random.uniform(0.85, 1.30)  # sometimes delayed
            delay_min = max(0, round((dur_hrs - planned_dur) * 60, 1))
            rows.append({
                "trip_id":          tid,
                "vehicle_id":       vid,
                "driver_id":        random.choice(active_drivers),
                "departure_date":   dep.date(),
                "arrival_date":     arr.date(),
                "planned_duration_hrs": round(planned_dur, 2),
                "actual_duration_hrs":  dur_hrs,
                "delay_minutes":    delay_min,
                "distance_miles":   round(random.uniform(10, 600), 1),
                "purpose":          random.choice(DISPATCH_PURPOSES),
                "origin_region":    random.choice(REGIONS),
                "destination_region": random.choice(REGIONS),
                "mission_success":  random.choices([1, 0], weights=[0.91, 0.09])[0],
                "incident_flag":    random.choices([0, 1], weights=[0.95, 0.05])[0],
            })
            tid += 1
    return pd.DataFrame(rows)

# ── BUILD & SAVE ──────────────────────────────────────────────────────────────
if __name__ == "__main__":
    print("Generating fleet data...")
    vehicles    = build_vehicles()
    drivers     = build_drivers()
    maintenance = build_maintenance(vehicles)
    fuel        = build_fuel(vehicles)
    trips       = build_trips(vehicles, drivers)

    print(f"  Vehicles:    {len(vehicles):,}")
    print(f"  Drivers:     {len(drivers):,}")
    print(f"  Maintenance: {len(maintenance):,}")
    print(f"  Fuel logs:   {len(fuel):,}")
    print(f"  Trips:       {len(trips):,}")

    conn = sqlite3.connect(DB_PATH)
    vehicles.to_sql("vehicles",       conn, if_exists="replace", index=False)
    drivers.to_sql("drivers",         conn, if_exists="replace", index=False)
    maintenance.to_sql("maintenance_logs", conn, if_exists="replace", index=False)
    fuel.to_sql("fuel_logs",          conn, if_exists="replace", index=False)
    trips.to_sql("trips",             conn, if_exists="replace", index=False)
    conn.close()

    print(f"\nDatabase saved → {DB_PATH}")

    # also export CSVs for GitHub
    csv_dir = os.path.join(SCRIPT_DIR, "csv")
    os.makedirs(csv_dir, exist_ok=True)
    vehicles.to_csv(f"{csv_dir}/vehicles.csv", index=False)
    drivers.to_csv(f"{csv_dir}/drivers.csv", index=False)
    maintenance.to_csv(f"{csv_dir}/maintenance_logs.csv", index=False)
    fuel.to_csv(f"{csv_dir}/fuel_logs.csv", index=False)
    trips.to_csv(f"{csv_dir}/trips.csv", index=False)
    print("CSVs exported.")