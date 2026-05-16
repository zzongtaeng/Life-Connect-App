import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io' show Platform;
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../profile_screen.dart';
import 'qr_scanner_screen.dart';

class AdminMainScreen extends StatefulWidget {
  const AdminMainScreen({super.key});

  @override
  State<AdminMainScreen> createState() => _AdminMainScreenState();
}

class _AdminMainScreenState extends State<AdminMainScreen> {
  List<dynamic> _members = [];
  Map<String, dynamic> _familyAttendance = {};
  bool _isLoadingMembers = true;
  bool _isLoadingAttendance = true;

  String get _baseUrl => 'http://192.168.1.151:3000';

  @override
  void initState() {
    super.initState();
    _fetchMembers();
    _fetchAttendance();
  }

  Future<void> _fetchMembers() async {
    try {
      final response = await http.get(Uri.parse('$_baseUrl/api/members')).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        setState(() {
          _members = json.decode(response.body);
          _isLoadingMembers = false;
        });
      }
    } catch (e) {
      debugPrint("Members Load Error: $e");
      setState(() => _isLoadingMembers = false);
    }
  }

  Future<void> _fetchAttendance() async {
    try {
      final response = await http.get(Uri.parse('$_baseUrl/api/attendance/family-status')).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        setState(() {
          _familyAttendance = json.decode(response.body);
          _isLoadingAttendance = false;
        });
      }
    } catch (e) {
      debugPrint("Attendance Load Error: $e");
      setState(() => _isLoadingAttendance = false);
    }
  }

  // QR 스캔 후 출석 처리하는 함수 (카메라 스캐너에서 호출)
  Future<void> _processQRScan(String qrData) async {
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/api/attendance/scan'),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"qr_data": qrData}),
      );
      
      final data = json.decode(response.body);
      if (response.statusCode == 200) {
        _fetchAttendance(); // 목록 갱신
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(data['message']), backgroundColor: Colors.green),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(data['message']), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      debugPrint("스캔 처리 오류: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F8FA),
        appBar: const TabBar(
          tabs: [
            Tab(text: "성도 관리", icon: Icon(Icons.people)),
            Tab(text: "출석 확인", icon: Icon(Icons.check_circle_outline)),
          ],
          labelColor: Colors.black,
          indicatorColor: Color(0xFF6397B5),
        ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(10.0),
            child: ElevatedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const QRScannerScreen()),
              ),
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text("출석 스캐너 열기"),
              style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 50)),
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildMemberManager(),
                _buildAttendanceStatus(),
              ],
            ),
          ),
        ],
        ),
        floatingActionButton: FloatingActionButton(
          backgroundColor: const Color(0xFF6397B5),
          onPressed: _showAddMemberDialog,
          child: const Icon(Icons.person_add, color: Colors.white),
        ),
      ),
    );
  }

  Widget _buildMemberManager() {
    if (_isLoadingMembers) return const Center(child: CircularProgressIndicator());
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: _members.length,
      itemBuilder: (context, index) {
        final member = _members[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15), side: BorderSide(color: Colors.grey.shade200)),
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text("${member['last_name']}${member['first_name']}", style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text("${member['church_title'] ?? '성도'} | ${member['life_team'] ?? '팀 없음'}"),
            trailing: const Icon(Icons.arrow_forward_ios, size: 14),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => ProfileScreen(
                    isAdmin: true, // 관리자 모드로 상세 보기 진입
                    personId: int.tryParse(member['person_id'].toString()),
                  ),
                ),
              ).then((_) => _fetchMembers()); // 돌아왔을 때 목록 갱신
            },
          ),
        );
      },
    );
  }

  Widget _buildAttendanceStatus() {
    if (_isLoadingAttendance) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.all(20),
      children: _familyAttendance.entries.map((entry) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 5),
              child: Text(entry.key, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            ...entry.value.map<Widget>((m) => CheckboxListTile(
              value: m['isPresent'] ?? false,
              title: Text("${m['name']} (${m['title'] ?? '성도'})"),
              activeColor: const Color(0xFF6397B5),
              onChanged: null, // 관리창에서는 조회용
            )).toList(),
            const Divider(),
          ],
        );
      }).toList(),
    );
  }

  void _showAddMemberDialog() {
    final fnController = TextEditingController();
    final lnController = TextEditingController();
    final phoneController = TextEditingController();
    final birthController = TextEditingController();
    final emailController = TextEditingController();
    final addressController = TextEditingController();
    final householdController = TextEditingController();
    
    String gender = 'Male';
    String maritalStatus = 'Single';
    String role = 'Member';
    String churchTitle = '성도';

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text("신규 성도 추가", style: TextStyle(fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: TextField(controller: lnController, decoration: const InputDecoration(labelText: "성"))),
                    const SizedBox(width: 10),
                    Expanded(child: TextField(controller: fnController, decoration: const InputDecoration(labelText: "이름"))),
                  ],
                ),
                TextField(controller: birthController, decoration: const InputDecoration(labelText: "생년월일 (YYYY-MM-DD)", hintText: "1990-01-01")),
                DropdownButtonFormField<String>(
                  value: gender,
                  decoration: const InputDecoration(labelText: "성별"),
                  items: const [DropdownMenuItem(value: 'Male', child: Text("남성")), DropdownMenuItem(value: 'Female', child: Text("여성"))],
                  onChanged: (v) => setDialogState(() => gender = v!),
                ),
                DropdownButtonFormField<String>(
                  value: maritalStatus,
                  decoration: const InputDecoration(labelText: "결혼 여부"),
                  items: const [DropdownMenuItem(value: 'Single', child: Text("미혼")), DropdownMenuItem(value: 'Married', child: Text("기혼"))],
                  onChanged: (v) => setDialogState(() => maritalStatus = v!),
                ),
                TextField(controller: phoneController, decoration: const InputDecoration(labelText: "연락처")),
                TextField(controller: emailController, decoration: const InputDecoration(labelText: "이메일")),
                TextField(controller: addressController, decoration: const InputDecoration(labelText: "주소 (Street)")),
                TextField(controller: householdController, decoration: const InputDecoration(labelText: "가족 이름 (Household)", hintText: "OOO님의 가족")),
                DropdownButtonFormField<String>(
                  value: churchTitle,
                  decoration: const InputDecoration(labelText: "직분"),
                  items: const ['성도', '집사', '권사', '안수집사', '전도사', '목사', '담임목사', '사모']
                      .map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                  onChanged: (v) => setDialogState(() => churchTitle = v!),
                ),
                DropdownButtonFormField<String>(
                  value: role,
                  decoration: const InputDecoration(labelText: "권한"),
                  items: const [DropdownMenuItem(value: 'Member', child: Text("일반 성도")), DropdownMenuItem(value: 'Admin', child: Text("관리자"))],
                  onChanged: (v) => setDialogState(() => role = v!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text("취소")),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6397B5)),
              onPressed: () async {
                final payload = {
                  "first_name": fnController.text,
                  "last_name": lnController.text,
                  "birthdate": birthController.text,
                  "gender": gender,
                  "marital_status": maritalStatus,
                  "mobile_phone": phoneController.text,
                  "email": emailController.text,
                  "address_street": addressController.text,
                  "household_name": householdController.text,
                  "membership_role": role,
                  "church_title": churchTitle,
                };
                
                try {
                  final res = await http.post(
                    Uri.parse('$_baseUrl/api/members'),
                    headers: {"Content-Type": "application/json"},
                    body: jsonEncode(payload),
                  );
                  if (res.statusCode == 201) {
                    Navigator.pop(context);
                    _fetchMembers();
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("성도가 성공적으로 등록되었습니다.")));
                  }
                } catch (e) {
                  debugPrint("Add Member Error: $e");
                }
              },
              child: const Text("등록", style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}