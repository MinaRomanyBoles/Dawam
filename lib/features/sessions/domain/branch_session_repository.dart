import 'session_models.dart';

abstract class BranchSessionRepository {
  Future<BranchSessionSnapshot> load(String companyId, String branchId);
  Future<BranchSessionSnapshot> control({
    required String companyId,
    required String branchId,
    required String action,
    bool? continuous,
    bool? requiresQr,
    bool? requiresLocation,
    DateTime? until,
  });
  Future<String> issueQr(String companyId, String branchId);
  Future<String> rotateQr(String companyId, String branchId);
  Future<String?> resolveBranchLink(Uri uri);
}
