| scheme | calldata B | tokens | exec | billed | regime | x 3,000 quote |
|---|---:|---:|---:|---:|---|---:|
| Falcon-512 NIST-compliant (sibling) | 1,888 | 6,760 | 4,713,576 | 4,761,616 | execution | 29.5x |
| Falcon-512 EVM-friendly (sibling) | 1,888 | 6,760 | 1,419,904 | 1,467,944 | execution | 29.5x |
| SLH-DSA-SHA2-128-24 (SP 800-230) | 4,036 | 15,688 | 139,472 | 223,224 | execution | 59.3x |
| leanSPHINCS 18+5+5 | 5,860 | 22,930 | 81,919 | 250,300 | **floor** | 83.4x |
| leanSPHINCS-layered 10+8+8 | 7,908 | 31,137 | 82,062 | 332,370 | **floor** | 110.8x |
| SLH-DSA-SHA2-128s optimized (FIPS 205) | 8,100 | 31,839 | 643,284 | 791,640 | execution | 113.1x |
| SLH-DSA-SHA2-128s reference (FIPS 205) | 8,100 | 31,839 | 4,273,260 | 4,421,616 | execution | 113.1x |

contamination as a fraction of each scheme exec gas (constant +30,519 caller-side):
  Falcon-512 NIST-compliant (sibling)      +30,519 =   0.65% of exec
  Falcon-512 EVM-friendly (sibling)        +30,519 =   2.15% of exec
  SLH-DSA-SHA2-128-24 (SP 800-230)         +30,519 =  21.88% of exec
  leanSPHINCS 18+5+5                       +30,519 =  37.26% of exec
  leanSPHINCS-layered 10+8+8               +30,519 =  37.19% of exec
  SLH-DSA-SHA2-128s optimized (FIPS 205)   +30,519 =   4.74% of exec
  SLH-DSA-SHA2-128s reference (FIPS 205)   +30,519 =   0.71% of exec
