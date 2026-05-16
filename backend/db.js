const { Pool } = require('pg');
require('dotenv').config();

const pool = new Pool({
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  host: process.env.DB_HOST,
  port: process.env.DB_PORT,
  database: process.env.DB_NAME,
});

pool.connect((err) => {
  if (err) {
    console.error('❌ PostgreSQL 연결 실패:', err.message);
  } else {
    console.log('✅ PostgreSQL 연결 성공!');
  }
});

module.exports = pool;