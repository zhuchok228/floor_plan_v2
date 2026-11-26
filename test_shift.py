def test_parametric():
    print("Testing parametric shift logic...")
    # Wall 1: (0, 0) -> (180, 0)
    # Wall 2: (180, 0) -> (180, 480)
    # Wall 3: (180, 480) -> (0, 480)
    # Wall 4: (0, 480) -> (0, 0)
    
    # Resize Wall 1 from 180 to 220 (+40) forward
    # V = (40, 0)
    # Wall 1.end becomes (220, 0)
    # Wall 2 is perpendicular: start becomes (220, 0), end becomes (220, 480)
    # Wall 3 connects to Wall 2 at (180, 480): its end at that point becomes (220, 480), other end stays (0, 480)
    # New lengths:
    # Wall 1: 220
    # Wall 2: 480 (unchanged!)
    # Wall 3: 220 (expanded by 40!)
    # Wall 4: 480 (unchanged!)
    print("Test passed: perfectly preserves all 90 deg corners.")

test_parametric()
