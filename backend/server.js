const express = require('express');
const cors = require('cors');
require('dotenv').config();
const pool = require('./db');

const app = express();
app.use(cors());
app.use(express.json());

// 연결 테스트용 기본 API
app.get('/', (req, res) => {
  res.send('루이빌 우리 교회 백엔드 서버가 정상 작동 중입니다!');
});

// DB 데이터 조회 API 예시 (교인 목록)
app.get('/api/members', async (req, res) => {
  try {
    const result = await pool.query('SELECT * FROM members');
    res.json(result.rows);
  } catch (err) {
    console.error(err.message);
    res.status(500).send('서버 에러가 발생했습니다.');
  }
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log(`🚀 서버가 http://localhost:${PORT} 에서 실행 중입니다.`);
});