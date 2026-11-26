import math

def calc_deductions(w_start, w_end, w_thick, other_walls):
    axial_vec = (w_end[0] - w_start[0], w_end[1] - w_start[1])
    axial_len = math.hypot(axial_vec[0], axial_vec[1])
    if axial_len < 1.0:
        return 0.0, 0.0
    dir_vec = (axial_vec[0] / axial_len, axial_vec[1] / axial_len)
    norm_vec = (-dir_vec[1], dir_vec[0])
    
    start_ded = 0.0
    end_ded = 0.0
    search_dist = max(38.0, w_thick * 2.5)
    
    for (o_start, o_end, o_thick) in other_walls:
        o_vec = (o_end[0] - o_start[0], o_end[1] - o_start[1])
        o_len = math.hypot(o_vec[0], o_vec[1])
        if o_len < 1.0:
            continue
        o_dir = (o_vec[0] / o_len, o_vec[1] / o_len)
        dot = abs(dir_vec[0] * o_dir[0] + dir_vec[1] * o_dir[1])
        if dot > 0.95:
            continue
            
        o_norm = (-o_dir[1], o_dir[0])
        half_other_t = o_thick / 2.0
        
        corners = [
            (o_start[0] + o_norm[0]*half_other_t, o_start[1] + o_norm[1]*half_other_t),
            (o_start[0] - o_norm[0]*half_other_t, o_start[1] - o_norm[1]*half_other_t),
            (o_end[0] + o_norm[0]*half_other_t, o_end[1] + o_norm[1]*half_other_t),
            (o_end[0] - o_norm[0]*half_other_t, o_end[1] - o_norm[1]*half_other_t),
        ]
        
        def proj_point(p, a, b):
            ab = (b[0] - a[0], b[1] - a[1])
            l2 = ab[0]*ab[0] + ab[1]*ab[1]
            if l2 < 1e-6:
                return a
            t = max(0.0, min(1.0, ((p[0]-a[0])*ab[0] + (p[1]-a[1])*ab[1]) / l2))
            return (a[0] + t*ab[0], a[1] + t*ab[1])

        # Start joint
        d_to_start = min(math.hypot(c[0] - w_start[0], c[1] - w_start[1]) for c in corners)
        p_start = proj_point(w_start, o_start, o_end)
        d_to_start = min(d_to_start, math.hypot(w_start[0] - p_start[0], w_start[1] - p_start[1]))
        
        if d_to_start <= search_dist:
            for c in corners:
                t = (c[0] - w_start[0]) * dir_vec[0] + (c[1] - w_start[1]) * dir_vec[1]
                perp = abs((c[0] - w_start[0]) * norm_vec[0] + (c[1] - w_start[1]) * norm_vec[1])
                if perp <= w_thick * 1.5 + 5.0 and 0.0 <= t <= axial_len * 0.55:
                    start_ded = max(start_ded, t)
            denom = dir_vec[0] * o_norm[0] + dir_vec[1] * o_norm[1]
            if abs(denom) > 0.1:
                for sign in [-1.0, 1.0]:
                    plane_pt = (o_start[0] + o_norm[0] * half_other_t * sign, o_start[1] + o_norm[1] * half_other_t * sign)
                    t_inter = ((plane_pt[0] - w_start[0]) * o_norm[0] + (plane_pt[1] - w_start[1]) * o_norm[1]) / denom
                    inter_pt = (w_start[0] + dir_vec[0] * t_inter, w_start[1] + dir_vec[1] * t_inter)
                    p_proj = proj_point(inter_pt, o_start, o_end)
                    if math.hypot(inter_pt[0] - p_proj[0], inter_pt[1] - p_proj[1]) <= half_other_t + 6.0 and 0.0 <= t_inter <= axial_len * 0.55:
                        start_ded = max(start_ded, t_inter)

        # End joint
        d_to_end = min(math.hypot(c[0] - w_end[0], c[1] - w_end[1]) for c in corners)
        p_end = proj_point(w_end, o_start, o_end)
        d_to_end = min(d_to_end, math.hypot(w_end[0] - p_end[0], w_end[1] - p_end[1]))
        
        if d_to_end <= search_dist:
            for c in corners:
                t = (w_end[0] - c[0]) * dir_vec[0] + (w_end[1] - c[1]) * dir_vec[1]
                perp = abs((w_end[0] - c[0]) * norm_vec[0] + (w_end[1] - c[1]) * norm_vec[1])
                if perp <= w_thick * 1.5 + 5.0 and 0.0 <= t <= axial_len * 0.55:
                    end_ded = max(end_ded, t)
            denom = dir_vec[0] * o_norm[0] + dir_vec[1] * o_norm[1]
            if abs(denom) > 0.1:
                for sign in [-1.0, 1.0]:
                    plane_pt = (o_start[0] + o_norm[0] * half_other_t * sign, o_start[1] + o_norm[1] * half_other_t * sign)
                    t_inter = ((w_end[0] - plane_pt[0]) * o_norm[0] + (w_end[1] - plane_pt[1]) * o_norm[1]) / denom
                    inter_pt = (w_end[0] - dir_vec[0] * t_inter, w_end[1] - dir_vec[1] * t_inter)
                    p_proj = proj_point(inter_pt, o_start, o_end)
                    if math.hypot(inter_pt[0] - p_proj[0], inter_pt[1] - p_proj[1]) <= half_other_t + 6.0 and 0.0 <= t_inter <= axial_len * 0.55:
                        end_ded = max(end_ded, t_inter)
                        
    return start_ded, end_ded

# Test case 1: Centerline 6850 mm room
s1, e1 = calc_deductions((0,0), (685, 0), 15, [((0,0), (0,300), 15), ((685,0), (685,300), 15)])
print('Test 1 (6850 mm):', s1*10, e1*10, '-> clear:', (685 - s1 - e1)*10, 'mm')

# Test case 2: Butt-joint 1500 mm room
s2, e2 = calc_deductions((0,0), (165, 0), 15, [((7.5, 0), (7.5, 200), 15), ((172.5, 0), (172.5, 200), 15)])
print('Test 2 (1500 mm):', s2*10, e2*10, '-> clear:', (165 - s2 - e2)*10, 'mm')

# Test case 3: 45 degree corner
s3, e3 = calc_deductions((0,0), (200, 0), 15, [((0,0), (-100, 100), 15), ((200,0), (300, 100), 15)])
print('Test 3 (45 deg):', s3*10, e3*10, '-> clear:', (200 - s3 - e3)*10, 'mm')
