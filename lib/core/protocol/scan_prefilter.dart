/// 扫描热路径的轻量预筛：逐段读 AD 字节，不构建 [AdStructure] 列表，
/// 判断广播是否可能包含 BP2001 的 Service Data（AD 0x16、值 >= 12 字节、
/// 以 `4C 4B` 开头）。
///
/// 必须是保守超集：返回 true 后仍由完整的 [hasBp2001ServiceData] 判定；
/// 只有确定不可能准入时才返回 false。
///
/// 不按字节值裁剪尾部 0x00：这里的广播由 universal_ble 重建，没有
/// scanRecord 的固定长度填充；MAC 末字节等有效载荷可能就是 0x00。
/// AD TLV 本身遇到 length=0 会停止，真实尾部填充无需预先裁剪。
bool mayContainBp2001Advertisement(List<int> rawAd) {
  var offset = 0;
  final end = rawAd.length;
  while (offset < end) {
    final length = rawAd[offset] & 0xFF;
    if (length == 0) break;
    final next = offset + length + 1;
    if (next > end) break;
    final type = rawAd[offset + 1] & 0xFF;
    final valueLength = length - 1;
    if (type == 0x16 &&
        valueLength >= 12 &&
        (rawAd[offset + 2] & 0xFF) == 0x4C &&
        (rawAd[offset + 3] & 0xFF) == 0x4B) {
      return true;
    }
    offset = next;
  }
  return false;
}
