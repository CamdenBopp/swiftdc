public final class K { var v = 1 }
public struct Inner { var a: Int64; var b: Int8 }
public struct Empty {}
public enum Dir { case n, s, e, w }
public enum SP { case some(Int), n1, n2 }
public enum One { case only(Int) }
public struct Wrapper { var k: K }

public struct S0 { var f0: Int; var f1: Int
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 101 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 103 }
}
@inline(never) public func a0_0(_ s: S0, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 105 }
@inline(never) public func b0_0(_ k: Int, _ s: S0) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 107 }
@inline(never) public func a0_1(_ s: S0, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 109 }
@inline(never) public func b0_1(_ k: Int, _ s: S0) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 111 }
public struct S1 { var f0: Int32; var f1: Int32
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 113 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 115 }
}
@inline(never) public func a1_0(_ s: S1, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 117 }
@inline(never) public func b1_0(_ k: Int, _ s: S1) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 119 }
@inline(never) public func a1_1(_ s: S1, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 121 }
@inline(never) public func b1_1(_ k: Int, _ s: S1) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 123 }
public struct S2 { var f0: Int8; var f1: Int64
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 125 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 127 }
}
@inline(never) public func a2_0(_ s: S2, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 129 }
@inline(never) public func b2_0(_ k: Int, _ s: S2) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 131 }
@inline(never) public func a2_1(_ s: S2, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 133 }
@inline(never) public func b2_1(_ k: Int, _ s: S2) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 135 }
public struct S3 { var f0: Int64; var f1: Int8; var f2: Int8
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 137 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 139 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2) &+ k &* 141 }
}
@inline(never) public func a3_0(_ s: S3, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 143 }
@inline(never) public func b3_0(_ k: Int, _ s: S3) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 145 }
@inline(never) public func a3_1(_ s: S3, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 147 }
@inline(never) public func b3_1(_ k: Int, _ s: S3) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 149 }
@inline(never) public func a3_2(_ s: S3, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 151 }
@inline(never) public func b3_2(_ k: Int, _ s: S3) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 153 }
public struct S4 { var f0: Bool; var f1: Bool; var f2: Int32
  @inline(never) public func m0(_ k: Int) -> Int { (f0 ? 3 : 4) &+ k &* 155 }
  @inline(never) public func m1(_ k: Int) -> Int { (f1 ? 3 : 4) &+ k &* 157 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2) &+ k &* 159 }
}
@inline(never) public func a4_0(_ s: S4, _ k: Int) -> Int { (s.f0 ? 3 : 4) &+ k &* 161 }
@inline(never) public func b4_0(_ k: Int, _ s: S4) -> Int { (s.f0 ? 3 : 4) &+ k &* 163 }
@inline(never) public func a4_1(_ s: S4, _ k: Int) -> Int { (s.f1 ? 3 : 4) &+ k &* 165 }
@inline(never) public func b4_1(_ k: Int, _ s: S4) -> Int { (s.f1 ? 3 : 4) &+ k &* 167 }
@inline(never) public func a4_2(_ s: S4, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 169 }
@inline(never) public func b4_2(_ k: Int, _ s: S4) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 171 }
public struct S5 { var f0: Float; var f1: Float
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0.bitPattern) &+ k &* 173 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1.bitPattern) &+ k &* 175 }
}
@inline(never) public func a5_0(_ s: S5, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 177 }
@inline(never) public func b5_0(_ k: Int, _ s: S5) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 179 }
@inline(never) public func a5_1(_ s: S5, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 181 }
@inline(never) public func b5_1(_ k: Int, _ s: S5) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 183 }
public struct S6 { var f0: Float; var f1: Int32
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0.bitPattern) &+ k &* 185 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 187 }
}
@inline(never) public func a6_0(_ s: S6, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 189 }
@inline(never) public func b6_0(_ k: Int, _ s: S6) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 191 }
@inline(never) public func a6_1(_ s: S6, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 193 }
@inline(never) public func b6_1(_ k: Int, _ s: S6) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 195 }
public struct S7 { var f0: Int32; var f1: Float
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 197 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1.bitPattern) &+ k &* 199 }
}
@inline(never) public func a7_0(_ s: S7, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 201 }
@inline(never) public func b7_0(_ k: Int, _ s: S7) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 203 }
@inline(never) public func a7_1(_ s: S7, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 205 }
@inline(never) public func b7_1(_ k: Int, _ s: S7) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 207 }
public struct S8 { var f0: Double; var f1: Int; var f2: Double
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0.bitPattern) &+ k &* 209 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 211 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2.bitPattern) &+ k &* 213 }
}
@inline(never) public func a8_0(_ s: S8, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 215 }
@inline(never) public func b8_0(_ k: Int, _ s: S8) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 217 }
@inline(never) public func a8_1(_ s: S8, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 219 }
@inline(never) public func b8_1(_ k: Int, _ s: S8) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 221 }
@inline(never) public func a8_2(_ s: S8, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2.bitPattern) &+ k &* 223 }
@inline(never) public func b8_2(_ k: Int, _ s: S8) -> Int { Int(truncatingIfNeeded: s.f2.bitPattern) &+ k &* 225 }
public struct S9 { var f0: Int16; var f1: Float16; var f2: Int16
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 227 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1.bitPattern) &+ k &* 229 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2) &+ k &* 231 }
}
@inline(never) public func a9_0(_ s: S9, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 233 }
@inline(never) public func b9_0(_ k: Int, _ s: S9) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 235 }
@inline(never) public func a9_1(_ s: S9, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 237 }
@inline(never) public func b9_1(_ k: Int, _ s: S9) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 239 }
@inline(never) public func a9_2(_ s: S9, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 241 }
@inline(never) public func b9_2(_ k: Int, _ s: S9) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 243 }
public struct S10 { var f0: Int16; var f1: Int16; var f2: Float16
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 245 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 247 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2.bitPattern) &+ k &* 249 }
}
@inline(never) public func a10_0(_ s: S10, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 251 }
@inline(never) public func b10_0(_ k: Int, _ s: S10) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 253 }
@inline(never) public func a10_1(_ s: S10, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 255 }
@inline(never) public func b10_1(_ k: Int, _ s: S10) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 257 }
@inline(never) public func a10_2(_ s: S10, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2.bitPattern) &+ k &* 259 }
@inline(never) public func b10_2(_ k: Int, _ s: S10) -> Int { Int(truncatingIfNeeded: s.f2.bitPattern) &+ k &* 261 }
public struct S11 { var f0: Dir; var f1: Int8
  @inline(never) public func m0(_ k: Int) -> Int { (f0 == .s ? 5 : 6) &+ k &* 263 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 265 }
}
@inline(never) public func a11_0(_ s: S11, _ k: Int) -> Int { (s.f0 == .s ? 5 : 6) &+ k &* 267 }
@inline(never) public func b11_0(_ k: Int, _ s: S11) -> Int { (s.f0 == .s ? 5 : 6) &+ k &* 269 }
@inline(never) public func a11_1(_ s: S11, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 271 }
@inline(never) public func b11_1(_ k: Int, _ s: S11) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 273 }
public struct S12 { var f0: Dir; var f1: Double
  @inline(never) public func m0(_ k: Int) -> Int { (f0 == .s ? 5 : 6) &+ k &* 275 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1.bitPattern) &+ k &* 277 }
}
@inline(never) public func a12_0(_ s: S12, _ k: Int) -> Int { (s.f0 == .s ? 5 : 6) &+ k &* 279 }
@inline(never) public func b12_0(_ k: Int, _ s: S12) -> Int { (s.f0 == .s ? 5 : 6) &+ k &* 281 }
@inline(never) public func a12_1(_ s: S12, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 283 }
@inline(never) public func b12_1(_ k: Int, _ s: S12) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 285 }
public struct S13 { var f0: Int?; var f1: Int8
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 287 }
}
@inline(never) public func a13_1(_ s: S13, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 289 }
@inline(never) public func b13_1(_ k: Int, _ s: S13) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 291 }
public struct S14 { var f0: Int32?; var f1: Int16
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 293 }
}
@inline(never) public func a14_1(_ s: S14, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 295 }
@inline(never) public func b14_1(_ k: Int, _ s: S14) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 297 }
public struct S15 { var f0: Double?; var f1: Double
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1.bitPattern) &+ k &* 299 }
}
@inline(never) public func a15_1(_ s: S15, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 301 }
@inline(never) public func b15_1(_ k: Int, _ s: S15) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 303 }
public struct S16 { var f0: String; var f1: Int
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 305 }
}
@inline(never) public func a16_1(_ s: S16, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 307 }
@inline(never) public func b16_1(_ k: Int, _ s: S16) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 309 }
public struct S17 { var f0: K; var f1: Int
  @inline(never) public func m0(_ k: Int) -> Int { unsafeBitCast(f0, to: Int.self) &+ k &* 311 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 313 }
}
@inline(never) public func a17_0(_ s: S17, _ k: Int) -> Int { unsafeBitCast(s.f0, to: Int.self) &+ k &* 315 }
@inline(never) public func b17_0(_ k: Int, _ s: S17) -> Int { unsafeBitCast(s.f0, to: Int.self) &+ k &* 317 }
@inline(never) public func a17_1(_ s: S17, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 319 }
@inline(never) public func b17_1(_ k: Int, _ s: S17) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 321 }
public struct S18 { var f0: K?; var f1: Bool
  @inline(never) public func m1(_ k: Int) -> Int { (f1 ? 3 : 4) &+ k &* 323 }
}
@inline(never) public func a18_1(_ s: S18, _ k: Int) -> Int { (s.f1 ? 3 : 4) &+ k &* 325 }
@inline(never) public func b18_1(_ k: Int, _ s: S18) -> Int { (s.f1 ? 3 : 4) &+ k &* 327 }
public struct S19 { var f0: Inner; var f1: Int8
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 329 }
}
@inline(never) public func a19_1(_ s: S19, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 331 }
@inline(never) public func b19_1(_ k: Int, _ s: S19) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 333 }
public struct S20 { var f0: (Int8, Int16); var f1: Int32
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 335 }
}
@inline(never) public func a20_1(_ s: S20, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 337 }
@inline(never) public func b20_1(_ k: Int, _ s: S20) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 339 }
public struct S21 { var f0: Empty; var f1: Int; var f2: Empty; var f3: Int
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 341 }
  @inline(never) public func m3(_ k: Int) -> Int { Int(truncatingIfNeeded: f3) &+ k &* 343 }
}
@inline(never) public func a21_1(_ s: S21, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 345 }
@inline(never) public func b21_1(_ k: Int, _ s: S21) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 347 }
@inline(never) public func a21_3(_ s: S21, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f3) &+ k &* 349 }
@inline(never) public func b21_3(_ k: Int, _ s: S21) -> Int { Int(truncatingIfNeeded: s.f3) &+ k &* 351 }
public struct S22 { var f0: Float; var f1: Float; var f2: Float; var f3: Float
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0.bitPattern) &+ k &* 353 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1.bitPattern) &+ k &* 355 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2.bitPattern) &+ k &* 357 }
  @inline(never) public func m3(_ k: Int) -> Int { Int(truncatingIfNeeded: f3.bitPattern) &+ k &* 359 }
}
@inline(never) public func a22_0(_ s: S22, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 361 }
@inline(never) public func b22_0(_ k: Int, _ s: S22) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 363 }
@inline(never) public func a22_1(_ s: S22, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 365 }
@inline(never) public func b22_1(_ k: Int, _ s: S22) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 367 }
@inline(never) public func a22_2(_ s: S22, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2.bitPattern) &+ k &* 369 }
@inline(never) public func b22_2(_ k: Int, _ s: S22) -> Int { Int(truncatingIfNeeded: s.f2.bitPattern) &+ k &* 371 }
@inline(never) public func a22_3(_ s: S22, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f3.bitPattern) &+ k &* 373 }
@inline(never) public func b22_3(_ k: Int, _ s: S22) -> Int { Int(truncatingIfNeeded: s.f3.bitPattern) &+ k &* 375 }
public struct S23 { var f0: Double; var f1: Double; var f2: Double; var f3: Double
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0.bitPattern) &+ k &* 377 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1.bitPattern) &+ k &* 379 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2.bitPattern) &+ k &* 381 }
  @inline(never) public func m3(_ k: Int) -> Int { Int(truncatingIfNeeded: f3.bitPattern) &+ k &* 383 }
}
@inline(never) public func a23_0(_ s: S23, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 385 }
@inline(never) public func b23_0(_ k: Int, _ s: S23) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 387 }
@inline(never) public func a23_1(_ s: S23, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 389 }
@inline(never) public func b23_1(_ k: Int, _ s: S23) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 391 }
@inline(never) public func a23_2(_ s: S23, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2.bitPattern) &+ k &* 393 }
@inline(never) public func b23_2(_ k: Int, _ s: S23) -> Int { Int(truncatingIfNeeded: s.f2.bitPattern) &+ k &* 395 }
@inline(never) public func a23_3(_ s: S23, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f3.bitPattern) &+ k &* 397 }
@inline(never) public func b23_3(_ k: Int, _ s: S23) -> Int { Int(truncatingIfNeeded: s.f3.bitPattern) &+ k &* 399 }
public struct S24 { var f0: Int; var f1: Int; var f2: Int; var f3: Int
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 401 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 403 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2) &+ k &* 405 }
  @inline(never) public func m3(_ k: Int) -> Int { Int(truncatingIfNeeded: f3) &+ k &* 407 }
}
@inline(never) public func a24_0(_ s: S24, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 409 }
@inline(never) public func b24_0(_ k: Int, _ s: S24) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 411 }
@inline(never) public func a24_1(_ s: S24, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 413 }
@inline(never) public func b24_1(_ k: Int, _ s: S24) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 415 }
@inline(never) public func a24_2(_ s: S24, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 417 }
@inline(never) public func b24_2(_ k: Int, _ s: S24) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 419 }
@inline(never) public func a24_3(_ s: S24, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f3) &+ k &* 421 }
@inline(never) public func b24_3(_ k: Int, _ s: S24) -> Int { Int(truncatingIfNeeded: s.f3) &+ k &* 423 }
public struct S25 { var f0: Int; var f1: Int; var f2: Int; var f3: Double
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 425 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 427 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2) &+ k &* 429 }
  @inline(never) public func m3(_ k: Int) -> Int { Int(truncatingIfNeeded: f3.bitPattern) &+ k &* 431 }
}
@inline(never) public func a25_0(_ s: S25, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 433 }
@inline(never) public func b25_0(_ k: Int, _ s: S25) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 435 }
@inline(never) public func a25_1(_ s: S25, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 437 }
@inline(never) public func b25_1(_ k: Int, _ s: S25) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 439 }
@inline(never) public func a25_2(_ s: S25, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 441 }
@inline(never) public func b25_2(_ k: Int, _ s: S25) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 443 }
@inline(never) public func a25_3(_ s: S25, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f3.bitPattern) &+ k &* 445 }
@inline(never) public func b25_3(_ k: Int, _ s: S25) -> Int { Int(truncatingIfNeeded: s.f3.bitPattern) &+ k &* 447 }
public struct S26 { var f0: Int; var f1: Int; var f2: Int; var f3: Int; var f4: Double
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 449 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 451 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2) &+ k &* 453 }
  @inline(never) public func m3(_ k: Int) -> Int { Int(truncatingIfNeeded: f3) &+ k &* 455 }
  @inline(never) public func m4(_ k: Int) -> Int { Int(truncatingIfNeeded: f4.bitPattern) &+ k &* 457 }
}
@inline(never) public func a26_0(_ s: S26, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 459 }
@inline(never) public func b26_0(_ k: Int, _ s: S26) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 461 }
@inline(never) public func a26_1(_ s: S26, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 463 }
@inline(never) public func b26_1(_ k: Int, _ s: S26) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 465 }
@inline(never) public func a26_2(_ s: S26, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 467 }
@inline(never) public func b26_2(_ k: Int, _ s: S26) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 469 }
@inline(never) public func a26_3(_ s: S26, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f3) &+ k &* 471 }
@inline(never) public func b26_3(_ k: Int, _ s: S26) -> Int { Int(truncatingIfNeeded: s.f3) &+ k &* 473 }
@inline(never) public func a26_4(_ s: S26, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f4.bitPattern) &+ k &* 475 }
@inline(never) public func b26_4(_ k: Int, _ s: S26) -> Int { Int(truncatingIfNeeded: s.f4.bitPattern) &+ k &* 477 }
public struct S27 { var f0: UInt8; var f1: UInt8; var f2: UInt8; var f3: UInt8; var f4: UInt8
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 479 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 481 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2) &+ k &* 483 }
  @inline(never) public func m3(_ k: Int) -> Int { Int(truncatingIfNeeded: f3) &+ k &* 485 }
  @inline(never) public func m4(_ k: Int) -> Int { Int(truncatingIfNeeded: f4) &+ k &* 487 }
}
@inline(never) public func a27_0(_ s: S27, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 489 }
@inline(never) public func b27_0(_ k: Int, _ s: S27) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 491 }
@inline(never) public func a27_1(_ s: S27, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 493 }
@inline(never) public func b27_1(_ k: Int, _ s: S27) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 495 }
@inline(never) public func a27_2(_ s: S27, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 497 }
@inline(never) public func b27_2(_ k: Int, _ s: S27) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 499 }
@inline(never) public func a27_3(_ s: S27, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f3) &+ k &* 501 }
@inline(never) public func b27_3(_ k: Int, _ s: S27) -> Int { Int(truncatingIfNeeded: s.f3) &+ k &* 503 }
@inline(never) public func a27_4(_ s: S27, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f4) &+ k &* 505 }
@inline(never) public func b27_4(_ k: Int, _ s: S27) -> Int { Int(truncatingIfNeeded: s.f4) &+ k &* 507 }
public struct S28 { var f0: Int32; var f1: Int64; var f2: Int32
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 509 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 511 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2) &+ k &* 513 }
}
@inline(never) public func a28_0(_ s: S28, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 515 }
@inline(never) public func b28_0(_ k: Int, _ s: S28) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 517 }
@inline(never) public func a28_1(_ s: S28, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 519 }
@inline(never) public func b28_1(_ k: Int, _ s: S28) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 521 }
@inline(never) public func a28_2(_ s: S28, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 523 }
@inline(never) public func b28_2(_ k: Int, _ s: S28) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 525 }
public struct S29 { var f0: Double; var f1: Float; var f2: Float
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0.bitPattern) &+ k &* 527 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1.bitPattern) &+ k &* 529 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2.bitPattern) &+ k &* 531 }
}
@inline(never) public func a29_0(_ s: S29, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 533 }
@inline(never) public func b29_0(_ k: Int, _ s: S29) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 535 }
@inline(never) public func a29_1(_ s: S29, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 537 }
@inline(never) public func b29_1(_ k: Int, _ s: S29) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 539 }
@inline(never) public func a29_2(_ s: S29, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2.bitPattern) &+ k &* 541 }
@inline(never) public func b29_2(_ k: Int, _ s: S29) -> Int { Int(truncatingIfNeeded: s.f2.bitPattern) &+ k &* 543 }
public struct S30 { var f0: Float; var f1: Double
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0.bitPattern) &+ k &* 545 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1.bitPattern) &+ k &* 547 }
}
@inline(never) public func a30_0(_ s: S30, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 549 }
@inline(never) public func b30_0(_ k: Int, _ s: S30) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 551 }
@inline(never) public func a30_1(_ s: S30, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 553 }
@inline(never) public func b30_1(_ k: Int, _ s: S30) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 555 }
public struct S31 { var f0: Bool
  @inline(never) public func m0(_ k: Int) -> Int { (f0 ? 3 : 4) &+ k &* 557 }
}
@inline(never) public func a31_0(_ s: S31, _ k: Int) -> Int { (s.f0 ? 3 : 4) &+ k &* 559 }
@inline(never) public func b31_0(_ k: Int, _ s: S31) -> Int { (s.f0 ? 3 : 4) &+ k &* 561 }
public struct S32 { var f0: Int8; var f1: Bool; var f2: Int16; var f3: Int32; var f4: Int64
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 563 }
  @inline(never) public func m1(_ k: Int) -> Int { (f1 ? 3 : 4) &+ k &* 565 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2) &+ k &* 567 }
  @inline(never) public func m3(_ k: Int) -> Int { Int(truncatingIfNeeded: f3) &+ k &* 569 }
  @inline(never) public func m4(_ k: Int) -> Int { Int(truncatingIfNeeded: f4) &+ k &* 571 }
}
@inline(never) public func a32_0(_ s: S32, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 573 }
@inline(never) public func b32_0(_ k: Int, _ s: S32) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 575 }
@inline(never) public func a32_1(_ s: S32, _ k: Int) -> Int { (s.f1 ? 3 : 4) &+ k &* 577 }
@inline(never) public func b32_1(_ k: Int, _ s: S32) -> Int { (s.f1 ? 3 : 4) &+ k &* 579 }
@inline(never) public func a32_2(_ s: S32, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 581 }
@inline(never) public func b32_2(_ k: Int, _ s: S32) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 583 }
@inline(never) public func a32_3(_ s: S32, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f3) &+ k &* 585 }
@inline(never) public func b32_3(_ k: Int, _ s: S32) -> Int { Int(truncatingIfNeeded: s.f3) &+ k &* 587 }
@inline(never) public func a32_4(_ s: S32, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f4) &+ k &* 589 }
@inline(never) public func b32_4(_ k: Int, _ s: S32) -> Int { Int(truncatingIfNeeded: s.f4) &+ k &* 591 }
public struct S33 { var f0: [Int]; var f1: Int
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 593 }
}
@inline(never) public func a33_1(_ s: S33, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 595 }
@inline(never) public func b33_1(_ k: Int, _ s: S33) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 597 }
public struct S34 { var f0: Int; var f1: (Int, Int)
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 599 }
}
@inline(never) public func a34_0(_ s: S34, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 601 }
@inline(never) public func b34_0(_ k: Int, _ s: S34) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 603 }
public struct S35 { var f0: Wrapper; var f1: Int
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 605 }
}
@inline(never) public func a35_1(_ s: S35, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 607 }
@inline(never) public func b35_1(_ k: Int, _ s: S35) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 609 }
public struct S36 { var f0: One; var f1: Int
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 611 }
}
@inline(never) public func a36_1(_ s: S36, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 613 }
@inline(never) public func b36_1(_ k: Int, _ s: S36) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 615 }
public struct S37 { var f0: SP; var f1: Int8
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 617 }
}
@inline(never) public func a37_1(_ s: S37, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 619 }
@inline(never) public func b37_1(_ k: Int, _ s: S37) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 621 }
public struct S38 { var f0: UnsafePointer<Int>; var f1: Int32
  @inline(never) public func m0(_ k: Int) -> Int { unsafeBitCast(f0, to: Int.self) &+ k &* 623 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 625 }
}
@inline(never) public func a38_0(_ s: S38, _ k: Int) -> Int { unsafeBitCast(s.f0, to: Int.self) &+ k &* 627 }
@inline(never) public func b38_0(_ k: Int, _ s: S38) -> Int { unsafeBitCast(s.f0, to: Int.self) &+ k &* 629 }
@inline(never) public func a38_1(_ s: S38, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 631 }
@inline(never) public func b38_1(_ k: Int, _ s: S38) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 633 }
public struct S39 { var f0: Character; var f1: Bool
  @inline(never) public func m1(_ k: Int) -> Int { (f1 ? 3 : 4) &+ k &* 635 }
}
@inline(never) public func a39_1(_ s: S39, _ k: Int) -> Int { (s.f1 ? 3 : 4) &+ k &* 637 }
@inline(never) public func b39_1(_ k: Int, _ s: S39) -> Int { (s.f1 ? 3 : 4) &+ k &* 639 }
public struct S40 { var f0: Int8; var f1: Int128
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 641 }
}
@inline(never) public func a40_0(_ s: S40, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 643 }
@inline(never) public func b40_0(_ k: Int, _ s: S40) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 645 }
public struct S41 { var f0: Float16; var f1: Dir; var f2: Int32
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0.bitPattern) &+ k &* 647 }
  @inline(never) public func m1(_ k: Int) -> Int { (f1 == .s ? 5 : 6) &+ k &* 649 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2) &+ k &* 651 }
}
@inline(never) public func a41_0(_ s: S41, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 653 }
@inline(never) public func b41_0(_ k: Int, _ s: S41) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 655 }
@inline(never) public func a41_1(_ s: S41, _ k: Int) -> Int { (s.f1 == .s ? 5 : 6) &+ k &* 657 }
@inline(never) public func b41_1(_ k: Int, _ s: S41) -> Int { (s.f1 == .s ? 5 : 6) &+ k &* 659 }
@inline(never) public func a41_2(_ s: S41, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 661 }
@inline(never) public func b41_2(_ k: Int, _ s: S41) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 663 }
public struct S42 { var f0: Bool?; var f1: Int8
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 665 }
}
@inline(never) public func a42_1(_ s: S42, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 667 }
@inline(never) public func b42_1(_ k: Int, _ s: S42) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 669 }
public struct S43 { var f0: Dir?; var f1: Dir; var f2: Int16
  @inline(never) public func m1(_ k: Int) -> Int { (f1 == .s ? 5 : 6) &+ k &* 671 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2) &+ k &* 673 }
}
@inline(never) public func a43_1(_ s: S43, _ k: Int) -> Int { (s.f1 == .s ? 5 : 6) &+ k &* 675 }
@inline(never) public func b43_1(_ k: Int, _ s: S43) -> Int { (s.f1 == .s ? 5 : 6) &+ k &* 677 }
@inline(never) public func a43_2(_ s: S43, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 679 }
@inline(never) public func b43_2(_ k: Int, _ s: S43) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 681 }
public struct S44 { var f0: Double; var f1: Double; var f2: Int8
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0.bitPattern) &+ k &* 683 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1.bitPattern) &+ k &* 685 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2) &+ k &* 687 }
}
@inline(never) public func a44_0(_ s: S44, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 689 }
@inline(never) public func b44_0(_ k: Int, _ s: S44) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 691 }
@inline(never) public func a44_1(_ s: S44, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 693 }
@inline(never) public func b44_1(_ k: Int, _ s: S44) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 695 }
@inline(never) public func a44_2(_ s: S44, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 697 }
@inline(never) public func b44_2(_ k: Int, _ s: S44) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 699 }
public struct S45 { var f0: UInt64
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 701 }
}
@inline(never) public func a45_0(_ s: S45, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 703 }
@inline(never) public func b45_0(_ k: Int, _ s: S45) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 705 }
public struct S46 { var f0: Double
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0.bitPattern) &+ k &* 707 }
}
@inline(never) public func a46_0(_ s: S46, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 709 }
@inline(never) public func b46_0(_ k: Int, _ s: S46) -> Int { Int(truncatingIfNeeded: s.f0.bitPattern) &+ k &* 711 }
public struct S47 { var f0: Int32; var f1: Int32; var f2: Int32; var f3: Int32
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 713 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1) &+ k &* 715 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2) &+ k &* 717 }
  @inline(never) public func m3(_ k: Int) -> Int { Int(truncatingIfNeeded: f3) &+ k &* 719 }
}
@inline(never) public func a47_0(_ s: S47, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 721 }
@inline(never) public func b47_0(_ k: Int, _ s: S47) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 723 }
@inline(never) public func a47_1(_ s: S47, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 725 }
@inline(never) public func b47_1(_ k: Int, _ s: S47) -> Int { Int(truncatingIfNeeded: s.f1) &+ k &* 727 }
@inline(never) public func a47_2(_ s: S47, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 729 }
@inline(never) public func b47_2(_ k: Int, _ s: S47) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 731 }
@inline(never) public func a47_3(_ s: S47, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f3) &+ k &* 733 }
@inline(never) public func b47_3(_ k: Int, _ s: S47) -> Int { Int(truncatingIfNeeded: s.f3) &+ k &* 735 }
public struct S48 { var f0: Int8; var f1: Double; var f2: Int8; var f3: Double
  @inline(never) public func m0(_ k: Int) -> Int { Int(truncatingIfNeeded: f0) &+ k &* 737 }
  @inline(never) public func m1(_ k: Int) -> Int { Int(truncatingIfNeeded: f1.bitPattern) &+ k &* 739 }
  @inline(never) public func m2(_ k: Int) -> Int { Int(truncatingIfNeeded: f2) &+ k &* 741 }
  @inline(never) public func m3(_ k: Int) -> Int { Int(truncatingIfNeeded: f3.bitPattern) &+ k &* 743 }
}
@inline(never) public func a48_0(_ s: S48, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 745 }
@inline(never) public func b48_0(_ k: Int, _ s: S48) -> Int { Int(truncatingIfNeeded: s.f0) &+ k &* 747 }
@inline(never) public func a48_1(_ s: S48, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 749 }
@inline(never) public func b48_1(_ k: Int, _ s: S48) -> Int { Int(truncatingIfNeeded: s.f1.bitPattern) &+ k &* 751 }
@inline(never) public func a48_2(_ s: S48, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 753 }
@inline(never) public func b48_2(_ k: Int, _ s: S48) -> Int { Int(truncatingIfNeeded: s.f2) &+ k &* 755 }
@inline(never) public func a48_3(_ s: S48, _ k: Int) -> Int { Int(truncatingIfNeeded: s.f3.bitPattern) &+ k &* 757 }
@inline(never) public func b48_3(_ k: Int, _ s: S48) -> Int { Int(truncatingIfNeeded: s.f3.bitPattern) &+ k &* 759 }
