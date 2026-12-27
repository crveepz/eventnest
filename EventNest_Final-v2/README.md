# EventNest — SSUET Campus Event Portal (Final v2)

Complete DBMS CCA project combining **MySQL 8**, **MongoDB**, **CSV bulk import**, and a **Flask** web portal.

## Setup & Run (VS Code / PowerShell)
1. **MySQL** (or run in MySQL Workbench):
   ```powershell
   Get-Content schema.sql | & "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p
   Get-Content demo.sql | & "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p
   ```
2. **MongoDB:**
   ```powershell
   Get-Content mongo.js | mongosh
   ```
3. **Python Backend:**
   Put your MySQL root password in `app.py` (`MYSQL_CONFIG["password"]`), then run:
   ```powershell
   python -m pip install -r requirements.txt
   python app.py
   ```
4. Open **http://127.0.0.1:5000** in your browser.

## CSV Bulk Import Demo
- Click **Import CSV** in the website navbar and upload `participants.csv`, OR run in PowerShell while `app.py` is running:
  ```powershell
  curl.exe -F "file=@participants.csv" http://127.0.0.1:5000/api/import-csv
  ```

## Backup & Restoration (Windows PowerShell)
```powershell
mysqldump -u root -p --routines --triggers --databases eventnest_db --result-file=backup.sql
mysql -u root -p -e "source backup.sql"

mongodump --db=eventnest_mongo --out=mongo_backup
mongorestore --drop mongo_backup
```

## Documentation Included
- **`ER_Diagram.md`** — Mermaid E-R diagram (paste into mermaid.live to export PNG/PDF).
- **`NORMALIZATION.md`** — Step-by-step 1NF, 2NF, 3NF, and BCNF functional dependencies.
