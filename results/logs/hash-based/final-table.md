
### Falcon-512 (sibling probe, for comparison -- not re-measured here)

| scheme | sig B | calldata B | zero B | tokens | exec gas | tx standard | tx floor | billed | billed/exec |
|---|---:|---:|---:|---:|---:|---:|---:|---|---:|
| Falcon-512 NIST-compliant | 666 | 1,888 | 264 | 6,760 | 4,713,576 | 4,761,616 | 88,600 | standard | 1.01x |
| Falcon-512 EVM-friendly | 666 | 1,888 | 264 | 6,760 | 1,419,904 | 1,467,944 | 88,600 | standard | 1.03x |

### Hash-based schemes measured in this probe

| scheme | sig B | calldata B | zero B | tokens | exec gas | tx standard | tx floor | billed | billed/exec |
|---|---:|---:|---:|---:|---:|---:|---:|---|---:|
| leanSPHINCS | 5,646 | 5,860 | 170 | 22,930 | 81,919 | 194,639 | 250,300 | **floor** | 3.06x |
| leanSPHINCS-layered v0 | 7,740 | 7,908 | 165 | 31,137 | 82,062 | 227,610 | 332,370 | **floor** | 4.05x |
| leanSPHINCS-layered v1 | 7,740 | 7,908 | 124 | 31,260 | 81,979 | 228,019 | 333,600 | **floor** | 4.07x |
| leanSPHINCS-layered v2 | 7,740 | 7,908 | 135 | 31,227 | 81,936 | 227,844 | 333,270 | **floor** | 4.07x |
| leanSPHINCS-layered v3 | 7,740 | 7,908 | 134 | 31,230 | 82,102 | 228,022 | 333,300 | **floor** | 4.06x |
| leanSPHINCS-layered v4 | 7,740 | 7,908 | 127 | 31,251 | 81,848 | 227,852 | 333,510 | **floor** | 4.07x |
| leanSPHINCS-layered v5 | 7,740 | 7,908 | 186 | 31,074 | 81,965 | 227,261 | 331,740 | **floor** | 4.05x |
| SLH-DSA-SHA2-128-24 | 3,856 | 4,036 | 152 | 15,688 | 139,472 | 223,224 | 177,880 | standard | 1.60x |

### Same measurements with a raised harness memory high-water mark

| scheme | sig B | calldata B | zero B | tokens | exec gas | tx standard | tx floor | billed | billed/exec |
|---|---:|---:|---:|---:|---:|---:|---:|---|---:|
| leanSPHINCS-layered v0 (mem 40k words) | 7,740 | 7,908 | 165 | 31,137 | 82,062 | 227,610 | 332,370 | **floor** | 4.05x |
| leanSPHINCS (mem 40k words) | 5,646 | 5,860 | 170 | 22,930 | 81,919 | 194,639 | 250,300 | **floor** | 3.06x |
| SLH-DSA-SHA2-128-24 (mem 40k words) | 3,856 | 4,036 | 152 | 15,688 | 139,472 | 223,224 | 177,880 | standard | 1.60x |

### Floor-regime test (floor binds iff exec < 6 x tokens)

| scheme | 6 x tokens | exec gas | verdict |
|---|---:|---:|---|
| Falcon-512 NIST-compliant | 40,560 | 4,713,576 | execution exceeds the floor threshold by 4,673,016 |
| Falcon-512 EVM-friendly | 40,560 | 1,419,904 | execution exceeds the floor threshold by 1,379,344 |
| leanSPHINCS | 137,580 | 81,919 | floor binds; 55,661 gas of execution is free |
| leanSPHINCS-layered v0 | 186,822 | 82,062 | floor binds; 104,760 gas of execution is free |
| leanSPHINCS-layered v1 | 187,560 | 81,979 | floor binds; 105,581 gas of execution is free |
| leanSPHINCS-layered v2 | 187,362 | 81,936 | floor binds; 105,426 gas of execution is free |
| leanSPHINCS-layered v3 | 187,380 | 82,102 | floor binds; 105,278 gas of execution is free |
| leanSPHINCS-layered v4 | 187,506 | 81,848 | floor binds; 105,658 gas of execution is free |
| leanSPHINCS-layered v5 | 186,444 | 81,965 | floor binds; 104,479 gas of execution is free |
| SLH-DSA-SHA2-128-24 | 94,128 | 139,472 | execution exceeds the floor threshold by 45,344 |

### Fit inside a block

| scheme | billed gas | % of 60M (last confirmed, Nov 2025) | % of 45M (prior) | max per block (60M) |
|---|---:|---:|---:|---:|
| Falcon-512 NIST-compliant | 4,761,616 | 7.936% | 10.581% | 12 |
| Falcon-512 EVM-friendly | 1,467,944 | 2.447% | 3.262% | 40 |
| leanSPHINCS | 250,300 | 0.417% | 0.556% | 239 |
| leanSPHINCS-layered v0 | 332,370 | 0.554% | 0.739% | 180 |
| leanSPHINCS-layered v1 | 333,600 | 0.556% | 0.741% | 179 |
| leanSPHINCS-layered v2 | 333,270 | 0.555% | 0.741% | 180 |
| leanSPHINCS-layered v3 | 333,300 | 0.555% | 0.741% | 180 |
| leanSPHINCS-layered v4 | 333,510 | 0.556% | 0.741% | 179 |
| leanSPHINCS-layered v5 | 331,740 | 0.553% | 0.737% | 180 |
| SLH-DSA-SHA2-128-24 | 223,224 | 0.372% | 0.496% | 268 |

### Dose-response: calldata floor vs signature size

| scheme | wire sig B | calldata B | x Falcon calldata | tx floor | x Falcon floor | x EIP-8052 3,000 quote |
|---|---:|---:|---:|---:|---:|---:|
| Falcon-512 NIST-compliant | 666 | 1,888 | 1.00x | 88,600 | 1.00x | 29.5x |
| leanSPHINCS | 5,646 | 5,860 | 3.10x | 250,300 | 2.83x | 83.4x |
| leanSPHINCS-layered v0 | 7,740 | 7,908 | 4.19x | 332,370 | 3.75x | 110.8x |
| leanSPHINCS-layered v1 | 7,740 | 7,908 | 4.19x | 333,600 | 3.77x | 111.2x |
| leanSPHINCS-layered v2 | 7,740 | 7,908 | 4.19x | 333,270 | 3.76x | 111.1x |
| leanSPHINCS-layered v3 | 7,740 | 7,908 | 4.19x | 333,300 | 3.76x | 111.1x |
| leanSPHINCS-layered v4 | 7,740 | 7,908 | 4.19x | 333,510 | 3.76x | 111.2x |
| leanSPHINCS-layered v5 | 7,740 | 7,908 | 4.19x | 331,740 | 3.74x | 110.6x |
| SLH-DSA-SHA2-128-24 | 3,856 | 4,036 | 2.14x | 177,880 | 2.01x | 59.3x |
