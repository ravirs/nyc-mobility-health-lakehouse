"""Access Ops: a care-coordinator app on Lakebase.

Reads synced gold tables from Postgres for millisecond lookups and writes coordinator notes
back transactionally. Borough scoping is enforced here because UC row filters do not travel
into Postgres (see lakebase/README.md).
"""
import os

import pandas as pd
import psycopg
import streamlit as st
from databricks.sdk import WorkspaceClient

SCHEMA = os.getenv("SERVING_SCHEMA", "serving")
BOROUGHS = ["Bronx", "Brooklyn", "Manhattan", "Queens", "Staten Island"]

st.set_page_config(page_title="Access Ops", layout="wide")
w = WorkspaceClient()


def user_groups(email: str) -> set[str]:
    """Group names of the signed-in user.

    Preferred: the user's own forwarded token (on-behalf-of-user, scope iam.current-user:read), which
    returns the user's groups directly. Fallback: SCIM lookup with the app's service principal.
    """
    token = st.context.headers.get("X-Forwarded-Access-Token")
    if token:
        me = WorkspaceClient(host=w.config.host, token=token, auth_type="pat").current_user.me()
        st.session_state["scope_source"] = "user token"
        return {g.display for g in (me.groups or [])}
    st.session_state["scope_source"] = "app service principal (SCIM)"
    uid = next(iter(w.users.list(filter=f'userName eq "{email}"', attributes="id"))).id
    return {
        g.display_name
        for g in w.groups.list(filter='displayName sw "care_region_" or displayName eq "phi_readers"', attributes="displayName,members")
        if any(m.value == uid for m in (g.members or []))
    }


def user_boroughs(email: str) -> tuple[list[str], str | None]:
    """Boroughs the signed-in coordinator may see. Fails closed: (boroughs, error)."""
    try:
        groups = user_groups(email)
        st.session_state["groups_seen"] = sorted(groups)
    except Exception as e:  # noqa: BLE001
        return [], f"group lookup failed: {e}"
    if "phi_readers" in groups:
        return BOROUGHS, None
    return [b for b in BOROUGHS if f"care_region_{b.lower().replace(' ', '_')}" in groups], None


@st.cache_resource(ttl=2700)  # OAuth tokens live 1 hour; reconnect before expiry
def connect():
    token = w.config.oauth_token().access_token
    return psycopg.connect(
        host=os.environ["PGHOST"], dbname=os.environ.get("PGDATABASE", "databricks_postgres"),
        user=os.environ["PGUSER"], password=token, sslmode="require", autocommit=True,
    )


email = st.context.headers.get("X-Forwarded-Email", "local@example.com")
allowed, lookup_error = user_boroughs(email)

st.title("NYC Care Access: ride operations")
st.caption(f"Signed in as {email}. Scope: {', '.join(allowed) or 'none'}. All data is synthetic.")
if lookup_error:
    st.error(lookup_error)
with st.expander("How was my scope decided?"):
    st.write({"source": st.session_state.get("scope_source"), "groups": st.session_state.get("groups_seen")})
if not allowed:
    st.warning("You are not in any care_region_* group.")
    st.stop()

conn = connect()
borough = st.selectbox("Borough", allowed)
latest = pd.read_sql(
    f"SELECT max(appointment_ts)::date AS d FROM {SCHEMA}.nemt_rides WHERE patient_borough = %(b)s", conn, params={"b": borough}
)["d"].iloc[0]
day = st.date_input("Appointment date", value=latest)

rides = pd.read_sql(
    f"""SELECT ride_id, appointment_ts, scheduled_pickup_ts, actual_pickup_ts, minutes_late, on_time, vendor
        FROM {SCHEMA}.nemt_rides
        WHERE patient_borough = %(b)s AND appointment_ts::date = %(d)s
        ORDER BY appointment_ts""",
    conn, params={"b": borough, "d": day},
)
c1, c2, c3 = st.columns(3)
c1.metric("Rides", len(rides))
c2.metric("On time", f"{rides['on_time'].mean():.0%}" if len(rides) else "n/a")
c3.metric("Median minutes late", f"{rides['minutes_late'].median():.1f}" if len(rides) else "n/a")
st.dataframe(rides, use_container_width=True, hide_index=True)

st.subheader("Add a coordinator note")
with st.form("note"):
    ride_id = st.selectbox("Ride", rides["ride_id"] if len(rides) else [])
    note = st.text_area("Note", max_chars=2000)
    if st.form_submit_button("Save") and ride_id and note:
        with conn.cursor() as cur:
            cur.execute(f"INSERT INTO {SCHEMA}.coordinator_notes (ride_id, author, note) VALUES (%s, %s, %s)", (ride_id, email, note))
        st.success("Saved")
