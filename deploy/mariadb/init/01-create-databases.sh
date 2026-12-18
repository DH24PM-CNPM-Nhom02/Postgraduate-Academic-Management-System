#!/bin/bash
set -e

mariadb -uroot -p"${MARIADB_ROOT_PASSWORD}" <<SQL

CREATE DATABASE IF NOT EXISTS auth_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

CREATE DATABASE IF NOT EXISTS phd_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

CREATE DATABASE IF NOT EXISTS document_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

CREATE DATABASE IF NOT EXISTS notification_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

CREATE USER IF NOT EXISTS 'auth_user'@'%'
  IDENTIFIED BY '${AUTH_DB_PASSWORD}';
GRANT ALL PRIVILEGES ON auth_db.* TO 'auth_user'@'%';

CREATE USER IF NOT EXISTS 'phd_user'@'%'
  IDENTIFIED BY '${PHD_DB_PASSWORD}';
GRANT ALL PRIVILEGES ON phd_db.* TO 'phd_user'@'%';

CREATE USER IF NOT EXISTS 'document_user'@'%'
  IDENTIFIED BY '${DOCUMENT_DB_PASSWORD}';
GRANT ALL PRIVILEGES ON document_db.* TO 'document_user'@'%';

CREATE USER IF NOT EXISTS 'notification_user'@'%'
  IDENTIFIED BY '${NOTIFICATION_DB_PASSWORD}';
GRANT ALL PRIVILEGES ON notification_db.* TO 'notification_user'@'%';

FLUSH PRIVILEGES;

SQL
