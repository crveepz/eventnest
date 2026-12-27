// =====================================================================
// EventNest — MongoDB Script (mongo.js)
// Run with: Get-Content mongo.js | mongosh
// =====================================================================

use('eventnest_mongo');

db.event_feedback.drop();
db.activity_logs.drop();

// 1. CREATE
db.event_feedback.insertMany([
    {
        event_id: 1,
        event_title: "Valorant Tournament (5v5)",
        student_roll: "2026S-BCYS-028",
        student_name: "Soban Ahmed",
        rating: 5,
        tags: ["lan", "esports", "hype"],
        comment: "Bracket ran right on schedule and the PCs had zero frame drops during the finals.",
        submitted_at: new Date("2026-12-30T17:30:00Z")
    },
    {
        event_id: 1,
        event_title: "Valorant Tournament (5v5)",
        student_roll: "2026S-BSE-011",
        student_name: "Areeba Khan",
        rating: 4,
        tags: ["competitive", "fun"],
        comment: "Crowd energy was insane. Next time add a bigger projector screen outside the lab.",
        submitted_at: new Date("2026-12-30T17:45:00Z")
    },
    {
        event_id: 2,
        event_title: "Inter-Dept Badminton Match",
        student_roll: "2026S-BEE-009",
        student_name: "Hamza Siddiqui",
        rating: 5,
        tags: ["sports", "badminton"],
        comment: "Good shuttlecocks and fair umpiring. Doubles final went to three sets!",
        submitted_at: new Date("2027-01-03T18:20:00Z")
    },
    {
        event_id: 3,
        event_title: "Winter Qawwali Night",
        student_roll: "2026S-BCS-045",
        student_name: "Zainab Tariq",
        rating: 5,
        tags: ["culture", "music", "chai"],
        comment: "Warm lights, great acoustics, and the Kashmiri chai stall ran out fast for a reason.",
        submitted_at: new Date("2027-01-08T22:15:00Z")
    }
]);

db.activity_logs.insertOne({
    event_id: 1,
    actor: "2026S-BCYS-016",
    action: "BULK_CSV_IMPORT",
    details: { rows_imported: 4, source_file: "participants.csv" },
    timestamp: new Date()
});

// 2. INDEXING
db.event_feedback.createIndex({ event_id: 1, rating: -1 }, { name: "idx_event_rating" });
db.event_feedback.createIndex({ tags: 1 }, { name: "idx_feedback_tags" });
db.activity_logs.createIndex({ timestamp: -1 }, { name: "idx_logs_ts" });

// 3. READ WITH PROJECTION
print("=== Feedback for Valorant Tournament (projection hides _id & roll) ===");
printjson(
    db.event_feedback.find(
        { event_id: 1, rating: { $gte: 4 } },
        { _id: 0, student_name: 1, rating: 1, comment: 1, tags: 1 }
    ).sort({ rating: -1 }).toArray()
);

// 4. UPDATE
db.event_feedback.updateOne(
    { event_id: 1, student_roll: "2026S-BSE-011" },
    { $set: { rating: 5 }, $push: { tags: "recommended" } }
);

// 5. DELETE
const tempDoc = db.event_feedback.insertOne({
    event_id: 99,
    student_roll: "TEMP-000",
    rating: 1,
    comment: "Temporary record for delete verification"
});
db.event_feedback.deleteOne({ _id: tempDoc.insertedId });

// 6. AGGREGATION
print("=== Aggregation: Top-Rated Campus Events ===");
printjson(
    db.event_feedback.aggregate([
        { $match: { rating: { $gte: 1 } } },
        {
            $group: {
                _id: "$event_id",
                event_title: { $first: "$event_title" },
                avg_rating: { $avg: "$rating" },
                total_reviews: { $sum: 1 }
            }
        },
        {
            $project: {
                _id: 0,
                event_id: "$_id",
                event_title: 1,
                avg_rating: { $round: ["$avg_rating", 2] },
                total_reviews: 1
            }
        },
        { $sort: { avg_rating: -1, total_reviews: -1 } }
    ]).toArray()
);
