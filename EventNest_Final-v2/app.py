"""
EventNest — Flask Web Portal & REST API (MySQL + MongoDB + CSV Import)
"""

import csv
import io
import os
from datetime import datetime
from flask import Flask, jsonify, render_template, request
import mysql.connector
from mysql.connector import Error as MySQLError
from pymongo import MongoClient, DESCENDING

app = Flask(__name__)

MYSQL_CONFIG = {
    "host": os.environ.get("MYSQL_HOST", "localhost"),
    "user": os.environ.get("MYSQL_USER", "root"),
    "password": os.environ.get("MYSQL_PASSWORD", "ayesha122008"),
    "database": os.environ.get("MYSQL_DB", "eventnest_db"),
}
MONGO_URI = os.environ.get("MONGO_URI", "mongodb://localhost:27017/")
MONGO_DB_NAME = os.environ.get("MONGO_DB", "eventnest_mongo")

mongo_client = MongoClient(MONGO_URI)
mongo_db = mongo_client[MONGO_DB_NAME]


def get_mysql_conn():
    return mysql.connector.connect(**MYSQL_CONFIG)


@app.route("/", methods=["GET"])
def home():
    return render_template("index.html")


@app.route("/api/health", methods=["GET"])
def health():
    return jsonify({"status": "ok", "service": "EventNest Campus Portal"})


@app.route("/api/events", methods=["GET"])
def list_upcoming_events():
    conn = get_mysql_conn()
    try:
        cur = conn.cursor(dictionary=True)
        cur.execute("SELECT * FROM vw_upcoming_events")
        rows = cur.fetchall()
        for r in rows:
            r["event_date"] = str(r["event_date"])
            r["start_time"] = str(r["start_time"])
            r["end_time"] = str(r["end_time"])
        return jsonify({"events": rows})
    finally:
        conn.close()


@app.route("/api/events", methods=["POST"])
def create_event():
    data = request.get_json(force=True)
    required = ["title", "category", "society_id", "venue_id", "event_date", "start_time", "end_time", "max_seats"]
    missing = [k for k in required if k not in data]
    if missing:
        return jsonify({"error": f"Missing required fields: {missing}"}), 400

    conn = get_mysql_conn()
    try:
        cur = conn.cursor()
        cur.execute(
            """
            INSERT INTO events
                (title, description, category, society_id, venue_id,
                 event_date, start_time, end_time, max_seats, available_seats, created_by)
            VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
            """,
            (
                data["title"],
                data.get("description", ""),
                data["category"],
                data["society_id"],
                data["venue_id"],
                data["event_date"],
                data["start_time"],
                data["end_time"],
                data["max_seats"],
                data["max_seats"],
                data.get("created_by"),
            ),
        )
        conn.commit()
        return jsonify({"message": "Event created", "event_id": cur.lastrowid}), 201
    except MySQLError as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 400
    finally:
        conn.close()


@app.route("/api/events/summary", methods=["GET"])
def event_attendance_summary():
    conn = get_mysql_conn()
    try:
        cur = conn.cursor(dictionary=True)
        cur.execute("SELECT * FROM vw_event_attendance_summary")
        return jsonify({"summary": cur.fetchall()})
    finally:
        conn.close()


@app.route("/api/register", methods=["POST"])
def register_student():
    data = request.get_json(force=True)
    event_id = data.get("event_id")
    full_name = (data.get("full_name") or "").strip()
    roll_no = (data.get("roll_no") or "").strip().upper()
    email = (data.get("email") or "").strip().lower()
    dept_id = int(data.get("dept_id", 1))

    if not event_id or not full_name or not roll_no or not email:
        return jsonify({"error": "Event, name, roll number, and email are required."}), 400

    conn = get_mysql_conn()
    try:
        cur = conn.cursor()

        # Check if this roll_no already exists in users
        cur.execute("SELECT user_id FROM users WHERE roll_no = %s", (roll_no,))
        row = cur.fetchone()

        if row:
            user_id = row[0]
        else:
            # Create the student in users first so FK on registrations stays valid
            cur.execute(
                """
                INSERT INTO users (roll_no, full_name, email, password_hash, role, dept_id)
                VALUES (%s, %s, %s, %s, 'student', %s)
                """,
                (roll_no, full_name, email, "pbkdf2:self_reg", dept_id),
            )
            user_id = cur.lastrowid
            conn.commit()

        # Register via stored procedure (TCL + triggers + audit log)
        result_args = cur.callproc("sp_register_student", (event_id, user_id, ""))
        message = result_args[2]
        status_code = 200 if "confirmed" in message.lower() else 409

        # Log activity in MongoDB (skip crash if MongoDB is offline)
        try:
            mongo_db.activity_logs.insert_one({
                "event_id": event_id,
                "user_id": user_id,
                "roll_no": roll_no,
                "action": "REGISTER_ATTEMPT",
                "message": message,
                "timestamp": datetime.utcnow(),
            })
        except Exception:
            pass

        return jsonify({"message": message}), status_code
    except MySQLError as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 400
    finally:
        conn.close()


@app.route("/api/register/cancel", methods=["POST"])
def cancel_registration():
    data = request.get_json(force=True)
    event_id = data.get("event_id")
    user_id = data.get("user_id")
    if not event_id or not user_id:
        return jsonify({"error": "event_id and user_id are required"}), 400

    conn = get_mysql_conn()
    try:
        cur = conn.cursor()
        result_args = cur.callproc("sp_cancel_registration", (event_id, user_id, ""))
        message = result_args[2]
        status_code = 200 if "cancelled" in message.lower() else 404
        return jsonify({"message": message}), status_code
    finally:
        conn.close()


@app.route("/api/import-csv", methods=["POST"])
def import_participants_csv():
    if "file" not in request.files:
        return jsonify({"error": "Upload a CSV file under form field 'file'"}), 400

    file_stream = io.StringIO(request.files["file"].read().decode("utf-8"))
    reader = csv.DictReader(file_stream)
    imported = 0
    errors = []

    conn = get_mysql_conn()
    try:
        cur = conn.cursor()
        for idx, row in enumerate(reader, start=1):
            event_id = int(row["event_id"])
            roll_no = row["roll_no"].strip()
            cur.execute("SELECT user_id FROM users WHERE roll_no = %s", (roll_no,))
            user_row = cur.fetchone()
            if not user_row:
                errors.append(f"Row {idx}: roll_no {roll_no} not found")
                continue
            args = cur.callproc("sp_register_student", (event_id, user_row[0], ""))
            if "confirmed" in args[2].lower():
                imported += 1
            else:
                errors.append(f"Row {idx}: {args[2]}")

        try:
            mongo_db.activity_logs.insert_one({
                "action": "BULK_CSV_IMPORT",
                "rows_imported": imported,
                "errors": errors,
                "timestamp": datetime.utcnow(),
            })
        except Exception:
            pass

        return jsonify({"imported": imported, "errors": errors})
    finally:
        conn.close()


@app.route("/api/feedback", methods=["POST"])
def add_feedback():
    data = request.get_json(force=True)
    required = ["event_id", "student_name", "rating", "comment"]
    missing = [k for k in required if k not in data]
    if missing:
        return jsonify({"error": f"Missing fields: {missing}"}), 400

    doc = {
        "event_id": int(data["event_id"]),
        "event_title": data.get("event_title", ""),
        "student_roll": data.get("student_roll", ""),
        "student_name": data["student_name"],
        "rating": int(data["rating"]),
        "tags": data.get("tags", []),
        "comment": data["comment"],
        "submitted_at": datetime.utcnow(),
    }
    res = mongo_db.event_feedback.insert_one(doc)
    return jsonify({"message": "Thanks! Your feedback was saved.", "id": str(res.inserted_id)}), 201


@app.route("/api/feedback/<int:event_id>", methods=["GET"])
def get_event_feedback(event_id):
    docs = list(
        mongo_db.event_feedback.find(
            {"event_id": event_id},
            {"_id": 0, "student_name": 1, "rating": 1, "comment": 1, "tags": 1},
        ).sort("rating", DESCENDING)
    )
    return jsonify({"event_id": event_id, "feedback": docs})


@app.route("/api/feedback/analytics", methods=["GET"])
def feedback_analytics():
    pipeline = [
        {"$match": {"rating": {"$gte": 1}}},
        {
            "$group": {
                "_id": "$event_id",
                "event_title": {"$first": "$event_title"},
                "avg_rating": {"$avg": "$rating"},
                "total_reviews": {"$sum": 1},
            }
        },
        {
            "$project": {
                "_id": 0,
                "event_id": "$_id",
                "event_title": 1,
                "avg_rating": {"$round": ["$avg_rating", 2]},
                "total_reviews": 1,
            }
        },
        {"$sort": {"avg_rating": -1, "total_reviews": -1}},
    ]
    results = list(mongo_db.event_feedback.aggregate(pipeline))
    return jsonify({"analytics": results})


if __name__ == "__main__":
    app.run(debug=True, port=5000)
