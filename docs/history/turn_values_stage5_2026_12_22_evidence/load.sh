#!/bin/bash
date
cat /proc/loadavg
ps -C julia -o psr,etime,stat | grep -v ' Z'
nvidia-smi --query-compute-apps=pid,process_name --format=csv
