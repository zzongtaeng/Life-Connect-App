import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io' show Platform;
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'main_tab_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();

  bool _isNameConfirmed = false; // 이름 입력 후 '다음'을 눌렀는지 여부
  bool _isNewUser = false; 
  int? _personId; // DB에서 받아온 사용자 ID 고정
  bool _isBusy = false; // 통신 중 여부

  // 플랫폼별 적절한 localhost 주소 설정
  String get _baseUrl {
    return 'http://192.168.1.151:3000';
  }

  // [API 호출] 성함 확인
  Future<void> _verifyMember() async {
    if (_nameController.text.isEmpty) return;
    setState(() => _isBusy = true);
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/api/auth/verify-member'),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"name": _nameController.text}),
      ).timeout(const Duration(seconds: 5));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        setState(() {
          _isNameConfirmed = true;
          _isNewUser = data['isNewUser'];
          // PostgreSQL BIGINT는 문자열로 들어올 수 있으므로 안전하게 파싱합니다.
          _personId = data['person_id'] is int 
              ? data['person_id'] 
              : int.tryParse(data['person_id'].toString());
        });
      } else {
        _showAlert(data['message'] ?? "등록된 성도님이 아닙니다.");
      }
    } catch (e) {
      debugPrint("VerifyMember Error: $e");
      _showAlert("서버 연결에 실패했습니다. 네트워크 상태나 서버 주소를 확인해주세요.");
    } finally {
      setState(() => _isBusy = false);
    }
  }

  // [API 호출] 로그인 또는 PIN 등록
  Future<void> _login() async {
    if (_pinController.text.length < 6) return;
    setState(() => _isBusy = true);
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/api/auth/login'),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"person_id": _personId, "pin": _pinController.text}),
      ).timeout(const Duration(seconds: 5));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => MainTabScreen(
            userName: _nameController.text,
            personId: _personId!, // ID 전달
            userPin: _pinController.text, // PIN 전달 추가
            isAdmin: data['membership_role'] == 'Admin',
            userTitle: data['church_title'] ?? '성도님',
          )),
        );
      } else {
        _showAlert(data['message'] ?? data['error'] ?? "로그인에 실패했습니다.");
      }
    } catch (e) {
      debugPrint("Login Error: $e");
      _showAlert("로그인 중 오류가 발생했습니다. 잠시 후 다시 시도해주세요.");
    } finally {
      setState(() => _isBusy = false);
    }
  }

  void _showAlert(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("알림"),
        content: Text(message),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text("확인"))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.primaryColor;
    final secondaryColor = theme.colorScheme.secondary;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: SingleChildScrollView(
          // 상단 여백 유지
          padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 80),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 40),

              // 1. 텍스트 로고 (기존 스타일 유지)
              RichText(
                text: TextSpan(
                  style: const TextStyle(
                    fontSize: 42,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.5,
                  ),
                  children: [
                    TextSpan(
                      text: "Life ",
                      style: TextStyle(color: primaryColor),
                    ),
                    TextSpan(
                      text: "Connect",
                      style: TextStyle(color: secondaryColor),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                "LOUISVILLE WOORI CHURCH",
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey,
                  letterSpacing: 4.0,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 80),

              // 2. 이름 입력 영역
              _buildInputLabel("성함"),
              TextField(
                controller: _nameController,
                enabled: !_isNameConfirmed, // 이름 확정 시 수정 불가 모드
                decoration: InputDecoration(
                  hintText: "성함을 입력하세요",
                  filled: true,
                  fillColor: _isNameConfirmed ? Colors.grey[200] : Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 20,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(15),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),

              // 3. PIN 입력 영역 (애니메이션 등장)
              AnimatedOpacity(
                duration: const Duration(milliseconds: 500),
                opacity: _isNameConfirmed ? 1.0 : 0.0,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.fastOutSlowIn,
                  height: _isNameConfirmed ? 160 : 0, // 스르륵 열리는 효과
                  child: SingleChildScrollView(
                    physics: const NeverScrollableScrollPhysics(),
                    child: Column(
                      children: [
                        const SizedBox(height: 30),
                        _buildInputLabel(
                          _isNewUser ? "새로운 PIN 설정 (6자리)" : "PIN 번호 입력",
                        ),
                        TextField(
                          controller: _pinController,
                          obscureText: true,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          style: const TextStyle(
                            letterSpacing: 10,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                          decoration: InputDecoration(
                            counterText: "",
                            hintText: "숫자 6자리",
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 20,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(15),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 40),

              // 4. 메인 버튼
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 65),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                  elevation: 0,
                ),
                onPressed: _isBusy ? null : (!_isNameConfirmed ? _verifyMember : _login),
                child: _isBusy 
                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : Text(
                      !_isNameConfirmed
                          ? "성함 확인"
                          : (_isNewUser ? "PIN 등록 및 입장" : "로그인"),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

              // 성함 수정 버튼
              if (_isNameConfirmed)
                TextButton(
                  onPressed: () => setState(() => _isNameConfirmed = false),
                  child: const Text(
                    "성함을 잘못 입력하셨나요?",
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInputLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 5, bottom: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Colors.black45,
          ),
        ),
      ),
    );
  }
}
