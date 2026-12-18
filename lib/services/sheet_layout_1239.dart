/// Toa do chuan hoa (0.0 -> 1.0) ben trong khung hinh chu nhat tao boi
/// 4 moc dinh vi den o 4 goc cua Phieu 1239/BGDDT-QLCL (QM 2025 - CV 1239).
class Sheet1239Layout {
  static const int warpedWidth = 1600;
  static const int warpedHeight = 2260;

  // Vung Muc 7: So bao danh (8 cot x 10 hang 0..9)
  static const double sbdStartX = 0.618;
  static const double sbdStepX = 0.0235;
  static const double sbdStartY = 0.068;
  static const double sbdStepY = 0.0178;

  // Vung Muc 8: Ma de thi (4 cot x 10 hang 0..9)
  static const double examCodeStartX = 0.848;
  static const double examCodeStepX = 0.0235;
  static const double examCodeStartY = 0.068;
  static const double examCodeStepY = 0.0178;

  // Phan I: 4 cot (1-10, 11-20, 21-30, 31-40), moi cau 4 o A, B, C, D
  static const List<double> part1ColStartX = [0.072, 0.312, 0.552, 0.792];
  static const double part1OptionStepX = 0.043;
  static const double part1StartY = 0.312;
  static const double part1RowStepY = 0.0205;

  // Phan II: 4 khung ngang, moi khung 2 cau (Cau 1-2, 3-4, 5-6, 7-8)
  // Moi cau gom 4 y (a, b, c, d), moi y 2 o (Dung, Sai)
  static const List<double> part2BlockStartX = [0.072, 0.312, 0.552, 0.792];
  static const double part2SubQuestionOffsetX = 0.105; // Khoang cach giua Cau le va Cau chan trong cung khung
  static const double part2SaiOffsetX = 0.038; // Khoang cach tu cot Dung sang cot Sai
  static const double part2StartY = 0.578;
  static const double part2RowStepY = 0.021;

  // Phan III: 6 khung doc (Cau 1 -> Cau 6), moi cau 4 cot x 12 hang (-, ',', 0..9)
  static const List<double> part3ColBlockStartX = [
    0.045,
    0.205,
    0.365,
    0.525,
    0.685,
    0.845,
  ];
  static const double part3DigitStepX = 0.0265;
  static const double part3StartY = 0.735;
  static const double part3RowStepY = 0.0195;

  // Vung trong goc duoi ben phai (duoi khung Cau 5 & Cau 6 Phan III) de ve bang ket qua
  static const double resultBoxX = 0.520;
  static const double resultBoxY = 0.945;
  static const double resultBoxW = 0.460;
  static const double resultBoxH = 0.145;
}
