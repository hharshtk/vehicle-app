import SwiftUI

extension VehicleBlueprint {
  /// What every car, pickup and van shares: body, shading, arches, glass and seams.
  private struct Car {
    let outline: Path
    let lowerShade: Path
    let glass: Path
    var pillars: [Path] = []
    var seams: [Path] = []
    var handles: [Path] = []
    let shoulder: Path
    let roof: Path
    let mirror: Path
    let flap: Path
    var trim: [Path] = []
    var extras = Sketch()
    let wheels: [Wheel]
    let headlight: Path
    let taillight: Path

    private static let reflection = Path(svg:
      """
      M 150 20 L 176 20 L 126 120 L 100 120 Z M 262 20 L 300 20 L 250 120 L 212 120 Z
      M 306 20 L 314 20 L 264 120 L 256 120 Z
      """)

    var blueprint: VehicleBlueprint {
      let arches = wheels.map { Path.circle($0.center.x, $0.center.y, $0.radius + 6) }
      let painted = arches.reduce(outline) { $0.subtracting($1) }
      var drawing = VehicleBlueprint(
        wheels: wheels, headlight: headlight, taillight: taillight, painted: painted, dustIsBehindWheels: true)
      drawing.behindWheels = Sketch { sketch in
        sketch.fill(outline, .paint)
        sketch.inside(outline) { inner in
          inner.fill(lowerShade, .shade)
          inner.line(shoulder, 1, .light, opacity: 0.62)
          inner.line(roof, 1.2, .light, opacity: 0.78)
          for seam in seams { inner.line(seam, 1, .arch, opacity: 0.62) }
          inner.line(flap, 1.4, .seam, opacity: 0.6)
          for path in trim { inner.fill(path, .trim) }
          for arch in arches {
            inner.line(arch, 8, .light, opacity: 0.22)
            inner.line(arch, 6, .seam, opacity: 0.64)
            inner.fill(arch, .arch)
          }
        }
        sketch.fill(glass, .glass)
        sketch.inside(glass) { inner in
          inner.fill(Self.reflection, .glassLight)
          for pillar in pillars { inner.line(pillar, 9, .trim) }
        }
        sketch.line(glass, 4, .metal, opacity: 0.62)
        sketch.line(glass, 3, .trim)
        for handle in handles {
          sketch.line(handle, 4, .seam)
          sketch.line(handle, 2, .light, opacity: 0.8)
        }
        sketch.line(outline, 0.9, .light, opacity: 0.32)
        sketch.fill(mirror, .paint)
        sketch.line(mirror, 1.5, .seam, opacity: 0.8)
        sketch.add(extras)
      }
      return drawing
    }
  }

  static let hatchback = Car(
    outline: Path(svg:
      """
      M 60 183 C 51 183 47 178 47 169 L 48 143 C 48 132 51 124 56 115 L 76 78 C 81 68 89 63 100 61
      C 142 55 204 55 238 60 C 264 65 286 82 309 103 C 342 105 382 111 406 121 C 422 128 431 139 432 153
      L 433 169 C 433 178 428 183 419 183 Z
      """),
    lowerShade: Path(svg: "M 40 153 C 130 145 340 144 440 156 L 440 200 L 40 200 Z"),
    glass: Path(svg: "M 86 103 L 100 77 C 103 72 109 69 116 68 C 152 64 204 64 234 68 C 254 72 277 89 298 108 L 101 106 Q 90 106 86 103 Z"),
    pillars: [Path(svg: "M 200 60 L 196 112"), Path(svg: "M 122 66 L 130 112")],
    seams: [
      Path(svg: "M 196 110 L 194 176"), Path(svg: "M 296 110 C 303 122 304 136 300 150 C 296 162 295 170 296 176"),
      Path(svg: "M 131 110 C 134 122 143 130 150 140 C 158 151 160 164 161 176"), Path(svg: "M 312 104 C 344 107 380 113 402 122"),
    ],
    handles: [Path(svg: "M 172 122 L 186 122"), Path(svg: "M 268 122 L 282 122")],
    shoulder: Path(svg: "M 52 128 C 130 115 330 116 426 136"),
    roof: Path(svg: "M 106 65 C 144 59 204 59 237 64 C 258 68 276 80 294 97"),
    mirror: Path(svg: "M 278 100 C 283 94 294 94 300 100 L 299 107 L 282 107 Q 277 105 278 100 Z"),
    flap: Path(svg: "M 86 122 L 102 120 L 103 134 L 87 136 Z"),
    trim: [
      Path(svg: "M 40 176 L 440 176 L 440 200 L 40 200 Z"), Path(svg: "M 398 163 L 440 160 L 440 200 L 392 200 Z"),
      Path(svg: "M 40 162 L 78 166 L 84 200 L 40 200 Z"),
    ],
    extras: Sketch { sketch in
      // Roof lip, windscreen, indicators and lower air intake catch different parts of the softbox.
      sketch.fill(Path(svg: "M 73 70 L 64 66 Q 74 62 101 61 L 90 66 Z"), .trim)
      sketch.fill(Path(svg: "M 257 67 C 273 72 293 88 309 103 L 303 104 Q 279 79 257 67 Z"), .glass)
      sketch.line(Path(svg: "M 279 105 L 299 105 L 303 110"), 3, .trim)
      sketch.line(Path(svg: "M 287 103 L 298 103"), 1, .metal)
      sketch.line(Path(svg: "M 168 172 L 291 172"), 1.2, .light, opacity: 0.5)
      sketch.fill(Path(svg: "M 404 149 L 432 146 L 432 155 L 411 157 Z"), .trim)
      sketch.line(Path(svg: "M 409 151 L 431 149"), 1.5, .darkMetal)
      sketch.line(Path(svg: "M 401 169 L 430 165 M 57 168 L 70 169"), 2, .darkMetal)
      sketch.line(Path(svg: "M 51 158 L 69 160"), 2, .light)
    },
    wheels: [Wheel(116, 32, .alloy), Wheel(352, 32, .alloy)],
    headlight: Path(svg: "M 383 121 C 408 122 421 130 428 141 L 405 137 Q 394 135 383 121 Z"),
    taillight: Path(svg: "M 56 116 L 84 111 Q 80 121 64 126 L 62 137 L 49 138 C 49 130 52 122 56 116 Z")
  ).blueprint

  static let sedan = Car(
    outline: Path(svg:
      """
      M 34 183 C 24 183 18 178 18 168 L 18 146 C 18 132 23 123 36 119 C 56 113 78 112 96 110
      C 114 100 130 84 148 74 C 168 63 232 59 260 63 C 286 68 314 89 336 108 C 374 110 414 116 440 126
      C 456 132 464 142 465 155 L 466 169 C 466 178 461 183 452 183 Z
      """),
    lowerShade: Path(svg: "M 10 153 C 120 146 370 145 470 156 L 470 200 L 10 200 Z"),
    glass: Path(svg: "M 118 109 C 130 100 143 88 157 80 C 178 72 230 70 256 73 C 278 78 300 93 319 109 Z"),
    pillars: [Path(svg: "M 226 62 L 222 114"), Path(svg: "M 160 70 L 166 114")],
    seams: [
      Path(svg: "M 222 110 L 220 176"), Path(svg: "M 322 111 C 330 123 331 137 327 150 C 323 162 322 170 322 176"),
      Path(svg: "M 160 111 C 158 122 150 128 148 138 C 146 152 154 164 156 176"),
      Path(svg: "M 340 109 C 374 112 410 118 434 127"), Path(svg: "M 98 111 C 76 113 56 115 40 120"),
    ],
    handles: [Path(svg: "M 196 122 L 210 122"), Path(svg: "M 294 122 L 308 122")],
    shoulder: Path(svg: "M 22 134 C 110 122 360 119 460 138"),
    roof: Path(svg: "M 152 77 C 172 67 232 63 259 67 C 282 72 306 88 324 104"),
    mirror: Path(svg: "M 308 100 C 314 95 325 96 329 101 C 331 107 325 111 316 110 C 309 109 306 104 308 100 Z"),
    flap: Path(svg: "M 74 124 L 90 122 L 91 136 L 75 138 Z"),
    trim: [
      Path(svg: "M 10 177 L 470 177 L 470 200 L 10 200 Z"), Path(svg: "M 430 165 L 470 162 L 470 200 L 424 200 Z"),
      Path(svg: "M 10 166 L 54 168 L 60 200 L 10 200 Z"),
    ],
    wheels: [Wheel(108, 32, .alloy), Wheel(380, 32, .alloy)],
    headlight: Path(svg: "M 421 126 C 441 128 456 136 463 146 C 452 148 437 146 428 139 C 422 134 420 130 421 126 Z"),
    taillight: Path(svg: "M 36 119 L 56 116 C 60 123 58 131 52 137 L 18 140 C 18 129 24 122 36 119 Z")
  ).blueprint

  static let suv = Car(
    outline: Path(svg:
      """
      M 46 178 C 36 178 31 173 31 164 L 32 112 C 32 101 35 93 40 85 L 57 54 C 62 45 69 41 80 40
      C 142 35 224 35 254 40 C 280 45 304 69 324 93 C 360 95 398 101 423 111 C 438 117 445 128 446 142
      L 447 164 C 447 173 442 178 433 178 Z
      """),
    lowerShade: Path(svg: "M 20 138 C 130 130 350 130 460 142 L 460 200 L 20 200 Z"),
    glass: Path(svg: "M 60 91 L 76 60 C 78 55 82 53 88 52 C 142 48 220 48 248 52 C 268 57 288 75 306 92 Z"),
    pillars: [Path(svg: "M 212 40 L 208 98"), Path(svg: "M 124 40 L 128 98")],
    seams: [
      Path(svg: "M 208 92 L 206 168"), Path(svg: "M 310 94 C 317 108 318 122 314 136 C 310 150 309 160 310 168"),
      Path(svg: "M 128 92 C 130 106 143 114 151 126 C 160 140 162 156 162 168"), Path(svg: "M 328 94 C 360 97 396 103 418 112"),
    ],
    handles: [Path(svg: "M 180 106 L 196 106"), Path(svg: "M 282 106 L 298 106")],
    shoulder: Path(svg: "M 34 118 C 130 106 350 104 442 124"),
    roof: Path(svg: "M 82 44 C 144 39 224 39 252 44 C 274 49 294 68 312 88"),
    mirror: Path(svg: "M 294 82 C 301 76 313 77 318 83 C 320 90 313 94 303 93 C 295 92 292 86 294 82 Z"),
    flap: Path(svg: "M 72 103 L 90 101 L 91 116 L 73 118 Z"),
    trim: [
      Path(svg: "M 20 166 L 460 166 L 460 200 L 20 200 Z"), .circle(110, 169, 49), .circle(368, 169, 49),
      Path(svg: "M 412 150 L 460 146 L 460 200 L 404 200 Z"), Path(svg: "M 20 148 L 68 152 L 74 200 L 20 200 Z"),
    ],
    extras: Sketch { sketch in
      sketch.line(Path(svg: "M 88 41 L 94 34 C 140 30 200 30 234 34 L 242 40"), 4.5, .trim)
      sketch.line(Path(svg: "M 166 172 L 312 172"), 3, .metal, opacity: 0.55)
    },
    wheels: [Wheel(110, 37, .rugged), Wheel(368, 37, .rugged)],
    headlight: Path(svg: "M 404 110 C 423 112 438 121 444 132 C 433 134 418 132 410 125 C 404 120 403 114 404 110 Z"),
    taillight: Path(svg: "M 41 86 L 54 84 C 58 98 57 112 52 124 L 32 125 C 31 110 34 97 41 86 Z")
  ).blueprint

  static let pickup = Car(
    outline: Path(svg:
      """
      M 20 175 C 13 175 10 171 10 164 L 10 110 C 10 104 13 101 19 101 L 176 101 L 184 60 C 186 50 192 45 203 44
      C 242 40 276 40 294 44 C 316 50 336 74 352 96 C 392 98 430 104 452 113 C 464 119 469 128 470 142
      L 471 163 C 471 171 467 175 459 175 Z
      """),
    lowerShade: Path(svg: "M 0 137 C 120 130 370 130 480 142 L 480 200 L 0 200 Z"),
    glass: Path(svg: "M 195 97 L 203 63 C 204 58 208 56 213 55 C 244 51 274 51 290 55 C 306 60 322 78 334 96 Z"),
    pillars: [Path(svg: "M 266 40 L 263 100")],
    seams: [
      Path(svg: "M 180 101 L 180 166"), Path(svg: "M 263 97 L 262 166"),
      Path(svg: "M 338 97 C 344 110 344 124 339 138 C 334 150 332 160 332 166"), Path(svg: "M 356 97 C 392 100 426 106 446 114"),
    ],
    handles: [Path(svg: "M 238 109 L 254 109"), Path(svg: "M 312 109 L 328 109")],
    shoulder: Path(svg: "M 12 119 C 130 114 370 108 466 126"),
    roof: Path(svg: "M 206 48 C 244 44 274 44 292 48 C 310 53 326 70 340 90"),
    mirror: Path(svg: "M 322 86 C 329 80 341 81 346 87 C 348 94 341 98 331 97 C 323 96 320 90 322 86 Z"),
    flap: Path(svg: "M 146 112 L 164 111 L 164 126 L 146 127 Z"),
    trim: [
      Path(svg: "M 0 166 L 480 166 L 480 200 L 0 200 Z"), .circle(98, 168, 47), .circle(386, 168, 47),
      Path(svg: "M 436 152 L 480 148 L 480 200 L 428 200 Z"), Path(svg: "M 0 152 L 36 154 L 40 200 L 0 200 Z"),
    ],
    extras: Sketch { sketch in
      sketch.line(Path(svg: "M 152 171 L 330 171"), 3.5, .metal, opacity: 0.55)
      sketch.line(Path(svg: "M 176 99 L 182 64"), 4, .trim)
      sketch.line(Path(svg: "M 14 101 L 172 101"), 4, .trim)
    },
    wheels: [Wheel(98, 37, .rugged), Wheel(386, 37, .rugged)],
    headlight: Path(svg: "M 436 113 L 460 119 C 465 124 468 131 469 137 L 444 134 C 437 128 435 120 436 113 Z"),
    taillight: Path(svg: "M 11 112 L 25 112 L 25 140 L 11 140 Z")
  ).blueprint

  static let van = Car(
    outline: Path(svg:
      """
      M 28 184 C 19 184 15 179 15 170 L 15 48 C 15 34 23 27 37 26 C 140 21 268 21 316 26 C 346 30 370 62 389 95
      C 416 101 441 111 453 129 C 461 141 464 155 464 170 C 464 180 460 184 451 184 Z
      """),
    lowerShade: Path(svg: "M 0 146 C 120 140 370 140 480 150 L 480 200 L 0 200 Z"),
    glass: Path(svg:
      """
      M 34 92 L 34 52 C 34 46 38 43 44 43 L 116 41 L 116 92 Z M 128 92 L 128 41 L 246 41 L 246 92 Z
      M 260 92 L 260 41 L 308 43 C 328 46 348 68 364 93 Z
      """),
    pillars: [Path(svg: "M 298 36 L 298 98")],
    seams: [
      Path(svg: "M 122 34 L 122 176"), Path(svg: "M 253 34 L 253 176"),
      Path(svg: "M 366 95 C 370 110 368 124 360 138 C 350 152 342 162 340 176"), Path(svg: "M 132 112 L 250 112"),
      Path(svg: "M 392 96 C 416 102 436 112 448 128"),
    ],
    handles: [Path(svg: "M 228 122 L 244 122"), Path(svg: "M 262 122 L 278 122")],
    shoulder: Path(svg: "M 17 106 C 130 102 340 100 410 106"),
    roof: Path(svg: "M 40 30 C 140 25 268 25 314 30 C 340 34 362 62 380 90"),
    mirror: Path(svg: "M 352 78 C 359 72 371 73 375 80 C 377 90 371 96 361 95 C 353 94 350 84 352 78 Z"),
    flap: Path(svg: "M 60 112 L 78 112 L 78 127 L 60 127 Z"),
    trim: [
      Path(svg: "M 0 177 L 480 177 L 480 200 L 0 200 Z"), Path(svg: "M 424 160 L 480 156 L 480 200 L 416 200 Z"),
      Path(svg: "M 0 164 L 44 166 L 48 200 L 0 200 Z"),
    ],
    wheels: [Wheel(98, 32, .van), Wheel(380, 32, .van)],
    headlight: Path(svg: "M 418 110 C 437 113 452 124 459 139 C 447 141 432 138 424 130 C 418 123 417 116 418 110 Z"),
    taillight: Path(svg: "M 16 104 L 28 104 L 28 146 L 16 146 Z")
  ).blueprint
}
