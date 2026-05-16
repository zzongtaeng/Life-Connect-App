const express = require('express');
const { Pool } = require('pg');
const cors = require('cors');
const { PKPass } = require('passkit-generator'); // 패키지 설치 필요: npm install passkit-generator
require('dotenv').config();

const app = express();
app.use(cors());
app.use(express.json());

// PostgreSQL 연결 설정
const pool = new Pool({
  user: process.env.DB_USER || 'postgres',
  host: process.env.DB_HOST || 'localhost',
  database: process.env.DB_NAME || 'church_db',
  password: process.env.DB_PASSWORD || 'password',
  port: process.env.DB_PORT || 5432,
});

// 0. 사용자 확인 API (LoginScreen - 성함 확인 버튼 대응)
app.post('/api/auth/verify-member', async (req, res) => {
  const { name, user_name } = req.body; 
  console.log(`[Verify] Request Name: ${name || user_name}`);

  const searchName = name || user_name; // 두 필드 모두 대응

  try {
    const query = `
      SELECT person_id, pin_code 
      FROM members 
      WHERE REPLACE(last_name || first_name, ' ', '') = REPLACE($1, ' ', '')
         OR REPLACE(first_name, ' ', '') = REPLACE($1, ' ', '')
      LIMIT 1`;
    const result = await pool.query(query, [searchName]);

    if (result.rows.length === 0) {
      return res.status(404).json({ 
        success: false, 
        message: "교회 명단에 등록되지 않은 성함입니다. 성함을 다시 확인하시거나 행정실에 문의해주세요." 
      });
    }

    const member = result.rows[0];
    
    console.log(`[Verify] Found PersonID: ${member.person_id}`);

    res.json({
      success: true,
      person_id: member.person_id,
      isNewUser: false, // PIN 변경 로직을 건너뛰기 위해 항상 false 반환
      message: "성함 확인 완료."
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// 0.1 PIN 로그인 및 등록 API (LoginScreen - 로그인/등록 버튼 대응)
app.post('/api/auth/login', async (req, res) => {
  const { person_id, pin } = req.body;
  console.log(`\n--- 로그인 시도 ---`);
  console.log(`입력된 ID: ${person_id}`);
  console.log(`입력된 PIN: "${pin}"`);

  try {
    // person_id가 문자열로 올 수 있으므로 정수형으로 변환하여 쿼리 (BIGINT 대응)
    const userQuery = 'SELECT pin_code, membership_role, church_title FROM members WHERE person_id = $1::BIGINT';
    const userResult = await pool.query(userQuery, [person_id]);

    if (userResult.rows.length === 0) {
      console.log(`결과: 실패 (사용자 없음)`);
      return res.status(404).json({ success: false, message: "사용자 정보를 찾을 수 없습니다. 다시 시도해주세요." });
    }

    const userData = userResult.rows[0];
    
    // DB의 PIN과 입력된 PIN에서 모든 공백(줄바꿈 포함)을 제거하고 문자열로 통일
    const dbPin = userData.pin_code ? String(userData.pin_code).replace(/\s/g, '') : "";
    const userPin = pin ? String(pin).replace(/\s/g, '') : "";

    console.log(`[PIN CHECK] DB값: [${dbPin}] (길이: ${dbPin.length})`);
    console.log(`[PIN CHECK] 입력값: [${userPin}] (길이: ${userPin.length})`);

    // 두 값이 비어있지 않고 정확히 일치하는지 확인
    if (dbPin.length > 0 && dbPin === userPin) {
      console.log(`결과: 성공 (PIN 일치)`);
      return res.json({ 
        success: true, 
        message: "로그인에 성공했습니다. 환영합니다!",
        membership_role: userData.membership_role,
        church_title: userData.church_title
      });
    } else {
      console.log(`결과: 실패 (PIN 불일치)`);
      return res.status(401).json({ 
        success: false, 
        message: "PIN 번호가 틀렸습니다. 다시 확인하고 입력해주세요." 
      });
    }
  } catch (err) {
    console.error("Login Error:", err);
    res.status(500).json({ success: false, message: `서버 오류: ${err.message}` });
  }
});

// 1. 성도 목록 조회 및 검색 (AdminMainScreen - _buildMemberManager 대응)
app.get('/api/members', async (req, res) => {
  try {
    const { search, life_team } = req.query;
    let query = 'SELECT * FROM members';
    let values = [];

    if (search || life_team) {
      query += " WHERE (first_name ILIKE $1 OR last_name ILIKE $1)";
      if (life_team) query += " AND life_team = $2";
      values = [`%${search || ''}%`, life_team].filter(Boolean);
    }

    const result = await pool.query(query, values);
    res.json(result.rows);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// 2. 새 성도 등록 (AdminMainScreen - _showAddMemberDialog 대응)
app.post('/api/members', async (req, res) => {
  const {
    first_name, last_name, mobile_phone, birthdate,
    gender, marital_status, email,
    address_street, address_city, address_state, address_zip,
    membership_role, life_team, church_title,
    household_name, campus_name, is_primary_contact
  } = req.body;
  
  try {
    const query = `
      INSERT INTO members (
        person_id, first_name, last_name, mobile_phone, birthdate, 
        gender, marital_status, email,
        address_street, address_city, address_state, address_zip,
        membership_role, life_team, church_title, 
        household_name, campus_name, is_primary_contact, pin_code, created_at
      )
      VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18, $19, NOW()) RETURNING *`;
    
    // person_id는 실제 운영 환경에선 Sequence를 쓰지만, 여기서는 고유한 BIGINT를 위해 timestamp 사용
    const person_id = Date.now();
    const values = [
      person_id, first_name, last_name, mobile_phone, birthdate,
      gender, marital_status, email,
      address_street, address_city, address_state, address_zip,
      membership_role || 'Member', life_team, church_title, 
      household_name, campus_name || 'Louisville Woori Church', is_primary_contact || false,
      '123456' // 초기 PIN 번호 기본값
    ];

    const result = await pool.query(query, values);
    res.status(201).json(result.rows[0]);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// 2.2 성도 정보 수정 (Admin/ProfileScreen 대응)
app.put('/api/members/:id', async (req, res) => {
  const { id } = req.params;
  const {
    first_name, last_name, mobile_phone, birthdate,
    gender, marital_status, email,
    address_street, address_city, address_state, address_zip,
    membership_role, life_team, church_title,
    household_name, campus_name, is_primary_contact
  } = req.body;

  try {
    const query = `
      UPDATE members SET 
        first_name = $1, last_name = $2, mobile_phone = $3, birthdate = $4,
        gender = $5, marital_status = $6, email = $7,
        address_street = $8, address_city = $9, address_state = $10, address_zip = $11,
        membership_role = $12, life_team = $13, church_title = $14,
        household_name = $15, campus_name = $16, is_primary_contact = $17,
        updated_at = NOW()
      WHERE person_id = $18 RETURNING *`;
    
    const values = [
      first_name, last_name, mobile_phone, birthdate,
      gender, marital_status, email,
      address_street, address_city, address_state, address_zip,
      membership_role, life_team, church_title,
      household_name, campus_name, is_primary_contact,
      id
    ];

    const result = await pool.query(query, values);
    if (result.rows.length === 0) {
      return res.status(404).json({ error: "성도를 찾을 수 없습니다." });
    }
    res.json(result.rows[0]);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// 2.3 PIN 번호 변경 API (ProfileScreen 대응)
app.put('/api/members/:id/pin', async (req, res) => {
  const { id } = req.params;
  const { old_pin, new_pin } = req.body;

  try {
    const userResult = await pool.query('SELECT pin_code FROM members WHERE person_id = $1::BIGINT', [id]);
    if (userResult.rows.length === 0) {
      return res.status(404).json({ success: false, message: "사용자를 찾을 수 없습니다." });
    }

    const dbPin = userResult.rows[0].pin_code ? String(userResult.rows[0].pin_code).replace(/\s/g, '') : "";
    const inputOldPin = String(old_pin).replace(/\s/g, '');

    // 기존 PIN 번호 검증
    if (dbPin !== inputOldPin) {
      return res.status(401).json({ success: false, message: "기존 PIN 번호가 일치하지 않습니다." });
    }

    // 새로운 PIN 번호로 업데이트
    await pool.query('UPDATE members SET pin_code = $1 WHERE person_id = $2::BIGINT', [new_pin, id]);
    res.json({ success: true, message: "PIN 번호가 성공적으로 변경되었습니다." });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
});

// 2.1 특정 성도 상세 정보 조회 (ProfileScreen 대응)
app.get('/api/members/:id', async (req, res) => {
  const { id } = req.params;
  try {
    // 성도 기본 정보 조회
    const memberResult = await pool.query('SELECT * FROM members WHERE person_id = $1', [id]);
    if (memberResult.rows.length === 0) {
      return res.status(404).json({ error: "성도를 찾을 수 없습니다." });
    }

    const member = memberResult.rows[0];

    // 가족 정보 조회 (가족 ID가 같은 다른 멤버들)
    let family = [];
    if (member.household_id) {
      const familyResult = await pool.query(
        'SELECT person_id, first_name, last_name, membership_role FROM members WHERE household_id = $1 AND person_id != $2',
        [member.household_id, id]
      );
      family = familyResult.rows;
    }

    res.json({ member, family });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// 3. 가족별 출석 데이터 조회 (AdminMainScreen - _buildAttendanceCheck 대응)
app.get('/api/attendance/family-status', async (req, res) => {
  try {
    const query = `
      SELECT 
        m.household_name,
        m.person_id,
        m.first_name,
        m.last_name,
        m.church_title,
        m.life_team,
        m.membership_role,
        COALESCE(a.status, false) as is_present
      FROM members m
      LEFT JOIN attendance a ON m.person_id = a.person_id AND a.attendance_date = CURRENT_DATE
      ORDER BY m.household_id;
    `;
    const result = await pool.query(query);
    
    // UI의 familyData 구조로 가공
    const grouped = result.rows.reduce((acc, row) => {
      const key = row.household_name || "기타";
      if (!acc[key]) acc[key] = [];
      acc[key].push({
        id: row.person_id,
        name: `${row.last_name}${row.first_name}`,
        title: row.church_title,
        lifeTeam: row.life_team,
        role: row.membership_role,
        isPresent: row.is_present
      });
      return acc;
    }, {});

    res.json(grouped);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// 3.1 UI 메타데이터 조회 (라이프팀 리스트, 직분 리스트 등 하드코딩 방지)
app.get('/api/metadata', async (req, res) => {
  try {
    const lifeTeams = await pool.query('SELECT DISTINCT life_team FROM members WHERE life_team IS NOT NULL');
    const titles = await pool.query('SELECT DISTINCT church_title FROM members WHERE church_title IS NOT NULL');
    
    res.json({
      lifeTeams: lifeTeams.rows.map(r => r.life_team),
      titles: titles.rows.map(r => r.church_title)
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// 5. 공지사항 조회 API (is_new 계산 포함)
app.get('/api/notices', async (req, res) => {
  try {
    const query = `
      SELECT 
        title, 
        TO_CHAR(created_at, 'YYYY-MM-DD') as date,
        CASE WHEN created_at >= CURRENT_DATE - INTERVAL '7 days' THEN true ELSE false END as is_new
      FROM notices
      WHERE is_active = true
      ORDER BY created_at DESC;
    `;
    const result = await pool.query(query);
    res.json(result.rows);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// 6. 장소 목록 및 예약 상태 조회
app.get('/api/facilities', async (req, res) => {
  const { date } = req.query; // 클라이언트로부터 'YYYY-MM-DD' 형식의 날짜를 받음
  const targetDate = date || new Date().toISOString().split('T')[0];

  try {
    const query = `
      SELECT 
        f.facility_id, 
        f.name, 
        f.icon_key,
        r.reservation_id,
        r.person_id as reserver_id,
        COALESCE(m.last_name || m.first_name, NULL) as reserved_by,
        r.reservation_time,
        CASE 
          WHEN r.reservation_id IS NOT NULL THEN '예약 완료'
          ELSE '사용 가능'
        END as status
      FROM facilities f
      LEFT JOIN reservations r ON f.facility_id = r.facility_id 
        AND r.reservation_date = $1 AND r.status = 'confirmed'
      LEFT JOIN members m ON r.person_id = m.person_id
      ORDER BY f.facility_id;
    `;
    const result = await pool.query(query, [targetDate]);
    res.json(result.rows);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// 7. 새로운 예약 등록
app.post('/api/reservations', async (req, res) => {
  const { facility_id, person_id, date, time } = req.body;
  try {
    const query = `
      INSERT INTO reservations (facility_id, person_id, reservation_date, reservation_time)
      VALUES ($1, $2, $3, $4)
      RETURNING *;
    `;
    const result = await pool.query(query, [facility_id, person_id, date, time]);
    res.status(201).json({ success: true, reservation: result.rows[0] });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// 8. 예약 취소 API (본인 확인 로직 포함)
app.post('/api/reservations/cancel', async (req, res) => {
  const { reservation_id, person_id } = req.body;
  try {
    // 본인의 예약인지 확인하면서 삭제 (또는 status를 'cancelled'로 변경)
    const query = `
      DELETE FROM reservations 
      WHERE reservation_id = $1 AND person_id = $2
      RETURNING *;
    `;
    const result = await pool.query(query, [reservation_id, person_id]);
    
    if (result.rows.length === 0) {
      return res.status(403).json({ success: false, message: "취소 권한이 없거나 존재하지 않는 예약입니다." });
    }
    res.json({ success: true, message: "예약이 취소되었습니다." });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// 9.1 개별 성도 오늘 출석 여부 조회
app.get('/api/attendance/status/:person_id', async (req, res) => {
  const { person_id } = req.params;
  try {
    const query = 'SELECT status FROM attendance WHERE person_id = $1 AND attendance_date = CURRENT_DATE';
    const result = await pool.query(query, [person_id]);
    // 데이터가 존재하면 출석한 것으로 간주
    res.json({ attended: result.rows.length > 0 });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// 9. QR 스캔 출석 처리 API
// 스캐너 기기에서 호출한다고 가정합니다.
app.post('/api/attendance/scan', async (req, res) => {
  const { qr_data } = req.body; // QR 데이터 형식: "박민우|123456"

  if (!qr_data || !qr_data.includes('|')) {
    return res.status(400).json({ success: false, message: "올바르지 않은 QR 코드 형식입니다." });
  }

  const [name, pin] = qr_data.split('|');

  try {
    // 1. 이름과 PIN이 일치하는 사용자 조회 (공백 제거 로직 포함)
    const userQuery = `
      SELECT person_id, first_name, last_name 
      FROM members 
      WHERE (REPLACE(last_name || first_name, ' ', '') = REPLACE($1, ' ', '') OR REPLACE(first_name, ' ', '') = REPLACE($1, ' ', ''))
        AND REPLACE(pin_code, ' ', '') = REPLACE($2, ' ', '')
    `;
    const userResult = await pool.query(userQuery, [name, pin]);

    if (userResult.rows.length === 0) {
      return res.status(404).json({ success: false, message: "성도 정보가 일치하지 않거나 등록되지 않았습니다." });
    }

    const personId = userResult.rows[0].person_id;
    const fullName = `${userResult.rows[0].last_name}${userResult.rows[0].first_name}`;

    // 2. 출석 기록 추가 (오늘 날짜)
    const attendanceQuery = `
      INSERT INTO attendance (person_id, attendance_date, status)
      VALUES ($1, CURRENT_DATE, TRUE)
      ON CONFLICT (person_id, attendance_date) DO UPDATE SET status = EXCLUDED.status
      RETURNING *;
    `;
    await pool.query(attendanceQuery, [personId]);

    res.json({ success: true, message: `${fullName}님, 출석 확인되었습니다.` });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// 10. Apple Wallet 패스 발급 API
app.get('/api/wallet/apple-pass/:person_id', async (req, res) => {
  const { person_id } = req.params;
  try {
    const result = await pool.query('SELECT * FROM members WHERE person_id = $1', [person_id]);
    if (result.rows.length === 0) return res.status(404).send("성도를 찾을 수 없습니다.");
    
    const member = result.rows[0];
    const fullName = `${member.last_name}${member.first_name}`;
    const qrData = `${fullName}|${member.pin_code}`;

    // Pass 생성 (실제 구현 시 인증서 파일들이 필요합니다)
    const pass = await PKPass.from({
      model: "./models/church_pass.pass", // 패스 디자인 템플릿 경로
      certificates: {
        wwdr: process.env.APPLE_WWDR_CERT,
        signerCert: process.env.APPLE_SIGNER_CERT,
        signerKey: process.env.APPLE_SIGNER_KEY,
        signerKeyPassword: process.env.APPLE_CERT_PASSWORD,
      },
    });

    pass.setBarcodes({
      format: "PKBarcodeFormatQR",
      message: qrData,
      messageEncoding: "iso-8859-1",
    });

    pass.primaryFields.add({
      key: "member",
      label: "성도명",
      value: fullName,
    });

    pass.secondaryFields.add({
      key: "title",
      label: "직분",
      value: member.church_title || "성도",
    });

    const buffer = pass.export();
    res.setHeader("Content-Type", "application/vnd.apple.pkpass");
    res.setHeader("Content-Disposition", "attachment; filename=church_pass.pkpass");
    res.send(buffer);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// 4. 출석 체크 업데이트
app.post('/api/attendance', async (req, res) => {
  const { person_id, is_present } = req.body;
  try {
    const query = `
      INSERT INTO attendance (person_id, attendance_date, status)
      VALUES ($1, CURRENT_DATE, $2)
      ON CONFLICT (person_id, attendance_date) DO UPDATE SET status = EXCLUDED.status;
    `;
    await pool.query(query, [person_id, is_present]);
    res.json({ success: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => console.log(`Server running on port ${PORT}`));