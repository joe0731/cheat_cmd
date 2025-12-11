#!/bin/bash
# Network Speed Test Script - Iterate servers, calculate averages and totals, draw ASCII charts

# Record start time
start_time=$(date +%s)

# Check if speedtest-cli is installed
if ! command -v speedtest-cli &> /dev/null; then
    echo ""
    echo "╔════════════════════════════════════════════════════════════════════════════════╗"
    echo "║                         ERROR: speedtest-cli NOT FOUND                         ║"
    echo "╠════════════════════════════════════════════════════════════════════════════════╣"
    echo "║  speedtest-cli is required but not installed.                                  ║"
    echo "║                                                                                ║"
    echo "║  To install, run one of the following commands:                                ║"
    echo "║                                                                                ║"
    echo "║    Ubuntu/Debian:  sudo apt install speedtest-cli                              ║"
    echo "║    CentOS/RHEL:    sudo yum install speedtest-cli                              ║"
    echo "║    Fedora:         sudo dnf install speedtest-cli                              ║"
    echo "║    Arch Linux:     sudo pacman -S speedtest-cli                                ║"
    echo "║    macOS:          brew install speedtest-cli                                  ║"
    echo "║    pip:            pip install speedtest-cli                                   ║"
    echo "╚════════════════════════════════════════════════════════════════════════════════╝"
    echo ""
    exit 1
fi

declare -a servers pings downloads uploads distances

echo "===== Fetching Server List ====="
server_list=$(speedtest-cli --list 2>/dev/null | grep -E '^\s*[0-9]+\)' | head -15)

if [[ -z "$server_list" ]]; then
    echo "Error: Unable to fetch server list" && exit 1
fi

echo "$server_list"
echo ""

count=0
sum_p=0 sum_d=0 sum_u=0

echo "===== Starting Tests ====="
while IFS= read -r line; do
    id=$(echo "$line" | grep -oE '^\s*[0-9]+' | tr -d ' ')
    dist=$(echo "$line" | grep -oE '\[[0-9.]+' | tr -d '[')
    name=$(echo "$line" | sed 's/^[^)]*) //' | sed 's/ \[.*//')
    
    [[ -z "$id" ]] && continue

    echo -e "\n--- [$((count+1))] Server $id: $name (${dist}km) ---"
    result=$(speedtest-cli --server "$id" --simple 2>/dev/null)
    
    p=$(echo "$result" | awk '/Ping/{print $2}')
    d=$(echo "$result" | awk '/Download/{print $2}')
    u=$(echo "$result" | awk '/Upload/{print $2}')
    
    if [[ -z "$p" || -z "$d" || -z "$u" ]]; then
        echo "Skipping (test failed)..."
        continue
    fi
    
    echo "Ping: ${p}ms | Download: ${d}Mb/s | Upload: ${u}Mb/s"
    
    servers+=("$id:$name")
    pings+=("$p")
    downloads+=("$d")
    uploads+=("$u")
    distances+=("$dist")
    
    sum_p=$(echo "$sum_p+$p" | bc -l)
    sum_d=$(echo "$sum_d+$d" | bc -l)
    sum_u=$(echo "$sum_u+$u" | bc -l)
    ((count++))
    
done <<< "$server_list"

if [[ $count -eq 0 ]]; then
    echo "Error: No valid test results" && exit 1
fi

# Calculate averages
avg_p=$(echo "scale=2; $sum_p/$count" | bc -l)
avg_d=$(echo "scale=2; $sum_d/$count" | bc -l)
avg_u=$(echo "scale=2; $sum_u/$count" | bc -l)

# Calculate variance and standard deviation
# Variance = sum((x - mean)^2) / n
sum_sq_p=0 sum_sq_d=0 sum_sq_u=0
for i in "${!pings[@]}"; do
    p=${pings[$i]}
    d=${downloads[$i]}
    u=${uploads[$i]}
    sum_sq_p=$(echo "$sum_sq_p + ($p - $avg_p)^2" | bc -l)
    sum_sq_d=$(echo "$sum_sq_d + ($d - $avg_d)^2" | bc -l)
    sum_sq_u=$(echo "$sum_sq_u + ($u - $avg_u)^2" | bc -l)
done

var_p=$(echo "scale=4; $sum_sq_p / $count" | bc -l)
var_d=$(echo "scale=4; $sum_sq_d / $count" | bc -l)
var_u=$(echo "scale=4; $sum_sq_u / $count" | bc -l)

# Standard deviation = sqrt(variance)
std_p=$(echo "scale=2; sqrt($var_p)" | bc -l)
std_d=$(echo "scale=2; sqrt($var_d)" | bc -l)
std_u=$(echo "scale=2; sqrt($var_u)" | bc -l)

# Coefficient of variation (CV) = std / mean * 100%
cv_p=$(echo "scale=2; ($std_p / $avg_p) * 100" | bc -l 2>/dev/null || echo "N/A")
cv_d=$(echo "scale=2; ($std_d / $avg_d) * 100" | bc -l 2>/dev/null || echo "N/A")
cv_u=$(echo "scale=2; ($std_u / $avg_u) * 100" | bc -l 2>/dev/null || echo "N/A")

# Draw ASCII charts
echo -e "\n===== Download Speed Distribution (Mb/s) ====="
max_d=0
for d in "${downloads[@]}"; do
    if (( $(echo "$d > $max_d" | bc -l) )); then max_d=$d; fi
done

for i in "${!servers[@]}"; do
    name=$(echo "${servers[$i]}" | cut -d: -f2 | cut -c1-20)
    d=${downloads[$i]}
    bar_len=$(echo "scale=0; ($d/$max_d)*50" | bc -l 2>/dev/null || echo 0)
    bar_len=${bar_len%.*}
    bar_len=${bar_len:-0}
    [[ $bar_len -lt 0 ]] && bar_len=0
    [[ $bar_len -gt 50 ]] && bar_len=50
    bar=$(printf '%*s' "$bar_len" '' | tr ' ' '█')
    printf "%-22s |%-50s| %8.2f\n" "$name" "$bar" "$d"
done

echo -e "\n===== Upload Speed Distribution (Mb/s) ====="
max_u=0
for u in "${uploads[@]}"; do
    if (( $(echo "$u > $max_u" | bc -l) )); then max_u=$u; fi
done

for i in "${!servers[@]}"; do
    name=$(echo "${servers[$i]}" | cut -d: -f2 | cut -c1-20)
    u=${uploads[$i]}
    bar_len=$(echo "scale=0; ($u/$max_u)*50" | bc -l 2>/dev/null || echo 0)
    bar_len=${bar_len%.*}
    bar_len=${bar_len:-0}
    [[ $bar_len -lt 0 ]] && bar_len=0
    [[ $bar_len -gt 50 ]] && bar_len=50
    bar=$(printf '%*s' "$bar_len" '' | tr ' ' '▓')
    printf "%-22s |%-50s| %8.2f\n" "$name" "$bar" "$u"
done

echo -e "\n===== Ping Latency Distribution (ms, lower is better) ====="
max_p=0
for p in "${pings[@]}"; do
    if (( $(echo "$p > $max_p" | bc -l) )); then max_p=$p; fi
done

for i in "${!servers[@]}"; do
    name=$(echo "${servers[$i]}" | cut -d: -f2 | cut -c1-20)
    p=${pings[$i]}
    bar_len=$(echo "scale=0; ($p/$max_p)*50" | bc -l 2>/dev/null || echo 0)
    bar_len=${bar_len%.*}
    bar_len=${bar_len:-0}
    [[ $bar_len -lt 0 ]] && bar_len=0
    [[ $bar_len -gt 50 ]] && bar_len=50
    bar=$(printf '%*s' "$bar_len" '' | tr ' ' '░')
    printf "%-22s |%-50s| %8.2f\n" "$name" "$bar" "$p"
done

# Draw Download vs Upload scatter plot (ASCII approximation)
echo -e "\n===== Download vs Upload Scatter Plot ====="
echo "  Upload(Mb/s)"
echo "    ^"

# Create 40x20 grid with better scaling
declare -A grid
grid_width=40
grid_height=20

for i in "${!downloads[@]}"; do
    d=${downloads[$i]}
    u=${uploads[$i]}
    # Calculate position with proper rounding
    x=$(echo "scale=2; ($d/$max_d)*($grid_width-1)" | bc -l 2>/dev/null || echo 0)
    y=$(echo "scale=2; ($u/$max_u)*($grid_height-1)" | bc -l 2>/dev/null || echo 0)
    # Round to nearest integer
    x=$(printf "%.0f" "$x")
    y=$(printf "%.0f" "$y")
    x=${x:-0}; y=${y:-0}
    # Clamp values
    [[ $x -lt 0 ]] && x=0
    [[ $x -ge $grid_width ]] && x=$((grid_width-1))
    [[ $y -lt 0 ]] && y=0
    [[ $y -ge $grid_height ]] && y=$((grid_height-1))
    # Store server index (use * if multiple points overlap)
    if [[ -n "${grid[$x,$y]}" ]]; then
        grid[$x,$y]="*"
    else
        grid[$x,$y]=$((i+1))
    fi
done

for ((y=grid_height-1; y>=0; y--)); do
    if [[ $y -eq $((grid_height-1)) ]]; then
        printf "%4.0f|" "$max_u"
    elif [[ $y -eq $((grid_height/2)) ]]; then
        mid_u=$(echo "scale=0; $max_u/2" | bc -l)
        printf "%4.0f|" "$mid_u"
    elif [[ $y -eq 0 ]]; then
        printf "   0|"
    else
        printf "    |"
    fi
    for ((x=0; x<grid_width; x++)); do
        if [[ -n "${grid[$x,$y]}" ]]; then
            val="${grid[$x,$y]}"
            if [[ "$val" == "*" ]]; then
                printf "*"
            elif [[ $val -lt 10 ]]; then
                printf "%d" "$val"
            else
                printf "%c" "$(echo "$val" | cut -c1)"
            fi
        else
            printf "."
        fi
    done
    echo ""
done
echo "    +----------------------------------------> Download(Mb/s)"
mid_d=$(echo "scale=0; $max_d/2" | bc -l)
printf "    0                   %-4.0f              %.0f\n" "$mid_d" "$max_d"

echo -e "\nLegend: Numbers correspond to server index (* = multiple servers)"
for i in "${!servers[@]}"; do
    name=$(echo "${servers[$i]}" | cut -d: -f2 | cut -c1-30)
    d=${downloads[$i]}
    u=${uploads[$i]}
    printf "  [%2d] %-32s D:%.1f U:%.1f\n" "$((i+1))" "$name" "$d" "$u"
done

# Calculate elapsed time
end_time=$(date +%s)
elapsed_time=$((end_time - start_time))
elapsed_min=$((elapsed_time / 60))
elapsed_sec=$((elapsed_time % 60))

echo -e "\n"
echo "╔════════════════════════════════════════════════════════════════════════════════════════════════════════════════════╗"
echo "║                                              Test Results Summary                                                  ║"
echo "╠════════════════════════════════════════════════════════════════════════════════════════════════════════════════════╣"
printf "║  Servers Tested: %-5d                                                                                            ║\n" "$count"
printf "║  Total Download: %10.2f Mb/s                                                                                     ║\n" "$sum_d"
printf "║  Total Upload:   %10.2f Mb/s                                                                                     ║\n" "$sum_u"
printf "║  Avg Ping:       %8.2f ms                                                                                        ║\n" "$avg_p"
printf "║  Avg Download:   %8.2f Mb/s                                                                                      ║\n" "$avg_d"
printf "║  Avg Upload:     %8.2f Mb/s                                                                                      ║\n" "$avg_u"
echo "╠════════════════════════════════════════════════════════════════════════════════════════════════════════════════════╣"
echo "║                                         Speed Variance Analysis                                                    ║"
echo "╠════════════════════════════════════════════════════════════════════════════════════════════════════════════════════╣"
printf "║  Download Variance:    %10.2f    Std Dev: %8.2f Mb/s    CV: %6.2f%%                                            ║\n" "$var_d" "$std_d" "$cv_d"
printf "║  Upload Variance:      %10.2f    Std Dev: %8.2f Mb/s    CV: %6.2f%%                                            ║\n" "$var_u" "$std_u" "$cv_u"
printf "║  Ping Variance:        %10.2f    Std Dev: %8.2f ms      CV: %6.2f%%                                            ║\n" "$var_p" "$std_p" "$cv_p"
echo "╠════════════════════════════════════════════════════════════════════════════════════════════════════════════════════╣"
echo "║  Note: CV (Coefficient of Variation) indicates stability - lower is more consistent                               ║"
echo "║        CV < 15%: Very stable | 15-30%: Moderate | > 30%: High variability                                         ║"
echo "╠════════════════════════════════════════════════════════════════════════════════════════════════════════════════════╣"
printf "║  Total Execution Time: %d seconds (%d min %d sec)                                                                 ║\n" "$elapsed_time" "$elapsed_min" "$elapsed_sec"
echo "╚════════════════════════════════════════════════════════════════════════════════════════════════════════════════════╝"


echo -e "\n===== Test Complete ====="

▶
◀ SUM