import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io' show Platform;
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:qr_flutter/qr_flutter.dart';
import 'profile_screen.dart';
import 'widgets/skeletons.dart';
import 'package:url_launcher/url_launcher.dart'; // 패키지 설치 필요: flutter pub add url_launcher
import 'admin/admin_main_screen.dart';

class MainTabScreen extends StatefulWidget {
  final String userName; // 로그인한 사용자 이름을 받습니다.
  final int personId;    // 로그인한 사용자 ID를 받습니다.
  final bool isAdmin;    // 관리자 여부
  final String userTitle; // 직급 (목사, 집사 등)
  final String userPin;   // QR 생성을 위한 PIN

  const MainTabScreen({
    super.key,
    required this.userName, // 필수 인자로 설정
    required this.personId,
    required this.userPin,
    required this.isAdmin,
    required this.userTitle,
  });

  @override
  State<MainTabScreen> createState() => _MainTabScreenState();
}

class _MainTabScreenState extends State<MainTabScreen> {
  int _selectedIndex = 0;

  bool _isLoadingNotices = true;
  List<dynamic> _notices = [];
  bool _isAttended = false; // 오늘 출석 여부 상태 추가
  
  // 예약 관련 상태
  List<dynamic> _facilities = [];
  bool _isLoadingFacilities = true;
  DateTime _selectedDate = DateTime.now(); // 선택된 예약 날짜

  String get _baseUrl => 'http://192.168.1.151:3000';

  @override
  void initState() {
    super.initState();
    _fetchNotices();
    _fetchFacilities(_selectedDate);
    _checkAttendanceStatus(); // 출석 상태 확인 호출
  }

  // 오늘 출석했는지 서버에 확인
  Future<void> _checkAttendanceStatus() async {
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/api/attendance/status/${widget.personId}')
      ).timeout(const Duration(seconds: 5));
      
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (mounted) {
          setState(() => _isAttended = data['attended']);
        }
      }
    } catch (e) {
      debugPrint("출석 상태 확인 실패: $e");
    }
  }

  Future<void> _fetchNotices() async {
    try {
      final response = await http.get(Uri.parse('$_baseUrl/api/notices')).timeout(const Duration(seconds: 5));
      
      if (response.statusCode == 200) {
        if (mounted) {
          setState(() {
            _notices = json.decode(response.body);
            _isLoadingNotices = false;
          });
        }
      }
    } catch (e) {
      print("공지사항 로딩 실패: $e");
      if (mounted) setState(() => _isLoadingNotices = false);
    }
  }

  Future<void> _fetchFacilities(DateTime date) async {
    setState(() => _isLoadingFacilities = true);
    final dateStr = date.toIso8601String().split('T')[0];
    
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/api/facilities?date=$dateStr')
      ).timeout(const Duration(seconds: 5));
      
      if (response.statusCode == 200) {
        if (mounted) {
          setState(() {
            _facilities = json.decode(response.body);
            _isLoadingFacilities = false;
          });
        }
      }
    } catch (e) {
      print("장소 정보 로딩 실패: $e");
      if (mounted) setState(() => _isLoadingFacilities = false);
    }
  }

  // --- [추가] 순차적 등장을 위한 애니메이션 위젯 ---
  Widget _buildAnimatedItem({required int delayMs, required Widget child}) {
    return TweenAnimationBuilder<double>(
      // 0.0에서 1.0으로 애니메이션 실행
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 800),
      // 지연 시간을 주어 순차적으로 나타나게 함 (간단한 지연 효과)
      curve: Interval(
        (delayMs / 1000).clamp(0.0, 1.0),
        1.0,
        curve: Curves.easeOutCubic,
      ),
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 30 * (1 - value)), // 아래에서 위로 30px 이동
            child: child,
          ),
        );
      },
      child: child,
    );
  }

  // 1. 홈 화면 컴포넌트 (애니메이션 적용)
  Widget _buildHomeScreen() {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 25),
      children: [
        _buildAnimatedItem(
          delayMs: 0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "반갑습니다,",
                    style: TextStyle(fontSize: 18, color: Colors.grey),
                  ),
                  Text(
                    "${widget.userName} ${widget.userTitle}", // DB에 등록된 직급 사용
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: theme.primaryColor,
                    ),
                  ),
                ],
              ),
              GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ProfileScreen(
                        isAdmin: false,
                        personId: widget.personId, // ID 전달
                      ),
                    ),
                  );
                },
                child: CircleAvatar(
                  radius: 25,
                  backgroundColor: theme.colorScheme.secondary.withOpacity(0.2),
                  child: Icon(
                    Icons.person_rounded,
                    color: theme.colorScheme.secondary,
                    size: 30,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 30),

        // [2단계] 출석 카드
        _buildAnimatedItem(
          delayMs: 150,
          child: _buildAttendanceStatusCard(
            isChecked: _isAttended, // 실제 상태 적용
            onTap: () => setState(() => _selectedIndex = 1),
          ),
        ),

        const SizedBox(height: 40),

        // [3단계] 공지사항 헤더
        _buildAnimatedItem(
          delayMs: 300,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                "📢 교회 공지사항",
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              TextButton(
                onPressed: () {},
                child: const Text("전체보기", style: TextStyle(color: Colors.grey)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        _isLoadingNotices
            ? const NoticeSkeleton(itemCount: 3) // 훨씬 깔끔해진 코드!
            : Column(
                children: _notices.asMap().entries.map((entry) {
                  int idx = entry.key;
                  var notice = entry.value;
                  return _buildAnimatedItem(
                    delayMs: 450 + (idx * 100),
                    child: _buildNoticeItem(
                      notice['title'],
                      notice['date'],
                      notice['is_new'],
                    ),
                  );
                }).toList(),
              ),
      ],
    );
  }

  // ... 나머지 위젯들 (이전과 동일)
  Widget _buildAttendanceStatusCard({
    required bool isChecked,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final primary = theme.primaryColor;
    final secondary = theme.colorScheme.secondary;

    return GestureDetector(
      onTap: isChecked ? null : onTap,
      child: Container(
        width: double.infinity,
        height: 160,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isChecked
                ? [secondary, const Color(0xFFFFD700)]
                : [primary, primary.withOpacity(0.7)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: (isChecked ? secondary : primary).withOpacity(0.4),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -20,
              top: -20,
              child: CircleAvatar(
                radius: 60,
                backgroundColor: Colors.white.withOpacity(0.1),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(25),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Icon(
                        isChecked ? Icons.verified : Icons.auto_awesome,
                        color: isChecked ? Colors.black87 : Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isChecked ? "축복합니다!" : "환영합니다!",
                        style: TextStyle(
                          color: isChecked
                              ? Colors.black87
                              : Colors.white.withOpacity(0.9),
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    isChecked ? "오늘 출석이 완료되었습니다" : "탭하여 출석 QR을 띄우세요",
                    style: TextStyle(
                      color: isChecked ? Colors.black : Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoticeItem(String title, String date, bool isNew) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: ListTile(
        title: Row(
          children: [
            if (isNew)
              Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondary,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  "NEW",
                  style: TextStyle(fontSize: 10, color: Colors.white),
                ),
              ),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        subtitle: Text(date),
        trailing: const Icon(Icons.arrow_forward_ios, size: 14),
        onTap: () {},
      ),
    );
  }

  // --- QR 스크린 및 예약 스크린 (애니메이션 적용 추천) ---
  Widget _buildQRScreen() {
    return _buildAnimatedItem(
      delayMs: 0,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              "아이패드 카메라에 보여주세요",
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            const Text(
              "화면을 밝게 하시면 인식이 더 잘 됩니다",
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
            const SizedBox(height: 40),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 20,
                  ),
                ],
                border: Border.all(
                  color: Theme.of(context).primaryColor,
                  width: 3,
                ),
              ),
              child: QrImageView(
                data: "${widget.userName}|${widget.userPin}", // 이름|PIN 형식으로 변경
                version: QrVersions.auto,
                size: 250.0,
              ),
            ),
            const SizedBox(height: 40),
            
            if (!kIsWeb && Platform.isIOS)
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: TextButton.icon(
                  onPressed: () async {
                    final url = Uri.parse('$_baseUrl/api/wallet/apple-pass/${widget.personId}');
                    if (await canLaunchUrl(url)) {
                      await launchUrl(url, mode: LaunchMode.externalApplication);
                    }
                  },
                  icon: const Icon(Icons.add_box_outlined),
                  label: const Text("Apple Wallet에 추가"),
                  style: TextButton.styleFrom(foregroundColor: Colors.black),
                ),
              ),

            Text(
              "${widget.userName} ${widget.userTitle}", // DB에 등록된 직급 적용
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).primaryColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReservationScreen() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // 날짜 선택 영역
        _buildAnimatedItem(
          delayMs: 0,
          child: Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("예약 확인 날짜", style: TextStyle(fontSize: 12, color: Colors.grey)),
                    const SizedBox(height: 4),
                    Text(
                      "${_selectedDate.year}년 ${_selectedDate.month}월 ${_selectedDate.day}일",
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                TextButton.icon(
                  icon: const Icon(Icons.calendar_today_outlined, size: 18),
                  label: const Text("변경"),
                  onPressed: () async {
                    final DateTime? picked = await showDatePicker(
                      context: context,
                      initialDate: _selectedDate,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 90)),
                    );
                    if (picked != null && picked != _selectedDate) {
                      setState(() => _selectedDate = picked);
                      _fetchFacilities(picked);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 30),
        _buildAnimatedItem(
          delayMs: 0,
          child: const Text(
            "모임 장소 예약",
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 20),
        if (_isLoadingFacilities)
          const Center(child: CircularProgressIndicator())
        else
          ..._facilities.asMap().entries.map((entry) {
            int idx = entry.key;
            var facility = entry.value;
            return _buildAnimatedItem(
              delayMs: 100 + (idx * 100),
              child: _buildRoomCard(facility),
            );
          }).toList(),
      ],
    );
  }

  Future<void> _selectReservation(BuildContext context, Map<String, dynamic> facility) async {
    final theme = Theme.of(context);
    String roomName = facility['name'];

    final DateTime? pickedDate = await showDatePicker(
      context: context,

      initialDate: DateTime.now(),

      firstDate: DateTime.now(),

      lastDate: DateTime.now().add(const Duration(days: 30)),

      helpText: "$roomName 예약 날짜 선택",

      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: theme.primaryColor, // 테마 컬러 적용

              onPrimary: Colors.white,

              onSurface: Colors.black,
            ),
          ),

          child: child!,
        );
      },
    );

    if (pickedDate != null) {
      final TimeOfDay? pickedTime = await showTimePicker(
        context: context,

        initialTime: TimeOfDay.now(),

        helpText: "$roomName 예약 시간 선택",
      );

      if (pickedTime != null) {
        _showConfirmDialog(context, facility, pickedDate, pickedTime);
      }
    }
  }

  void _showCancelDialog(BuildContext context, Map<String, dynamic> facility) {
    final theme = Theme.of(context);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("예약 취소", style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text("${facility['name']} 예약을 취소하시겠습니까?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("닫기", style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () async {
              try {
                final response = await http.post(
                  Uri.parse('$_baseUrl/api/reservations/cancel'),
                  headers: {"Content-Type": "application/json"},
                  body: jsonEncode({
                    "reservation_id": facility['reservation_id'],
                    "person_id": widget.personId,
                  }),
                );

                if (response.statusCode == 200) {
                  Navigator.pop(context);
                  _fetchFacilities(_selectedDate); // 예약 현황 새로고침
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("예약이 취소되었습니다.")),
                  );
                }
              } catch (e) {
                Navigator.pop(context);
                print("취소 실패: $e");
              }
            },
            child: const Text("예약 취소", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showConfirmDialog(
    BuildContext context,

    Map<String, dynamic> facility,

    DateTime date,

    TimeOfDay time,
  ) {
    final theme = Theme.of(context);

    showDialog(
      context: context,

      builder: (context) => AlertDialog(
        title: const Text(
          "예약 확인",

          style: TextStyle(fontWeight: FontWeight.bold),
        ),

        content: Text(
          "장소: ${facility['name']}\n"
          "날짜: ${date.year}년 ${date.month}월 ${date.day}일\n"
          "시간: ${time.format(context)}\n\n"
          "이 정보로 예약하시겠습니까?",

          style: const TextStyle(fontSize: 16),
        ),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),

            child: const Text("취소", style: TextStyle(color: Colors.grey)),
          ),

          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: theme.colorScheme.secondary, // 테마 컬러 적용
            ),
            onPressed: () async {
              try {
                final response = await http.post(
                  Uri.parse('$_baseUrl/api/reservations'),
                  headers: {"Content-Type": "application/json"},
                  body: jsonEncode({
                    "facility_id": facility['facility_id'],
                    "person_id": widget.personId,
                    "date": date.toIso8601String().split('T')[0],
                    "time": "${time.hour}:${time.minute}:00"
                  }),
                );

                if (response.statusCode == 201) {
                  Navigator.pop(context);
                  _fetchFacilities(_selectedDate); // 현재 날짜 상태 업데이트
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text("${facility['name']} 예약이 완료되었습니다!"),
                      backgroundColor: theme.primaryColor,
                    ),
                  );
                }
              } catch (e) {
                Navigator.pop(context);
                print("예약 실패: $e");
              }
            },

            child: const Text(
              "예약 확정",

              style: TextStyle(
                color: Colors.black,

                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(70),
        child: AppBar(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          elevation: 0,
          title: Padding(
            padding: const EdgeInsets.only(left: 10, top: 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RichText(
                  text: TextSpan(
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1.2,
                    ),
                    children: [
                      TextSpan(
                        text: "Life ",
                        style: TextStyle(color: theme.primaryColor),
                      ),
                      TextSpan(
                        text: "Connect",
                        style: TextStyle(color: theme.colorScheme.secondary),
                      ),
                    ],
                  ),
                ),
                const Text(
                  "LOUISVILLE WOORI CHURCH",
                  style: TextStyle(
                    color: Colors.grey,
                    fontSize: 10,
                    letterSpacing: 1.5,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 20, top: 10),
              child: IconButton(
                icon: const Icon(Icons.notifications_none_rounded),
                onPressed: () {},
              ),
            ),
          ],
        ),
      ),
      // IndexedStack을 사용하되, 각 화면 내에서 개별 애니메이션이 작동하도록 함
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          _buildHomeScreen(),
          _buildQRScreen(),
          _buildReservationScreen(),
          if (widget.isAdmin) const AdminMainScreen(), // 전달받은 관리자 여부 사용
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        selectedItemColor: theme.colorScheme.secondary,
        unselectedItemColor: Colors.grey,
        type: BottomNavigationBarType.fixed, // 탭이 4개일 때는 fixed가 안정적입니다
        onTap: (index) => setState(() => _selectedIndex = index),
        items: [
          const BottomNavigationBarItem(
            icon: Icon(Icons.home_filled),
            label: "홈",
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.qr_code_scanner),
            label: "출석",
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.calendar_month),
            label: "예약",
          ),
          if (widget.isAdmin)
            const BottomNavigationBarItem(
              icon: Icon(Icons.admin_panel_settings),
              label: "관리",
            ),
        ],
      ),
    );
  }

  Widget _buildRoomCard(Map<String, dynamic> facility) {
    final theme = Theme.of(context);
    String name = facility['name'];
    String status = facility['status'];
    String? reservedBy = facility['reserved_by'];
    bool isAvailable = status == "사용 가능";
    
    // 본인 예약 여부 확인 (BIGINT 타입 대응을 위해 문자열 비교 권장)
    bool isMyReservation = facility['reserver_id']?.toString() == widget.personId.toString();
    
    // 아이콘 매핑
    IconData icon;
    switch(facility['icon_key']) {
      case 'coffee': icon = Icons.coffee; break;
      case 'groups': icon = Icons.groups; break;
      default: icon = Icons.church;
    }

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 15),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Colors.grey.shade200),
        borderRadius: BorderRadius.circular(15),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isAvailable
              ? theme.primaryColor.withOpacity(0.1)
              : Colors.grey.shade100,
          child: Icon(
            icon,
            color: isAvailable ? theme.primaryColor : Colors.grey,
          ),
        ),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(
          isAvailable ? status : "$status ($reservedBy)",
          style: TextStyle(
            color: isAvailable ? theme.primaryColor : Colors.redAccent,
            fontWeight: isAvailable ? FontWeight.normal : FontWeight.bold,
          ),
        ),
        trailing: ElevatedButton(
          onPressed: isAvailable 
              ? () => _selectReservation(context, facility) 
              : (isMyReservation ? () => _showCancelDialog(context, facility) : null),
          style: ElevatedButton.styleFrom(
            backgroundColor: isAvailable
                ? theme.colorScheme.secondary
                : (isMyReservation ? Colors.redAccent.withOpacity(0.8) : Colors.grey.shade300),
            foregroundColor: isAvailable || isMyReservation ? Colors.black : Colors.grey,
            elevation: 0,
          ),
          child: Text(
            isAvailable ? "예약하기" : (isMyReservation ? "취소하기" : "예약완료"),
            style: TextStyle(
              color: isAvailable ? Colors.black : (isMyReservation ? Colors.white : Colors.grey),
              fontWeight: FontWeight.bold
            ),
          ),
        ),
      ),
    );
  }
}
