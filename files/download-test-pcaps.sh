#!/bin/bash

URLS="https://www.malware-traffic-analysis.net/2022/03/21/2022-03-21-traffic-analysis-exercise.pcap.zip \
    https://www.malware-traffic-analysis.net/2022/02/23/2022-02-23-traffic-analysis-exercise.pcap.zip \
    https://www.malware-traffic-analysis.net/2022/01/07/2022-01-07-traffic-analysis-exercise.pcap.zip \
    https://www.malware-traffic-analysis.net/2021/12/08/2021-12-08-ISC-Forensic-Challenge.pcap.zip \
    https://www.malware-traffic-analysis.net/2021/10/22/2021-10-22-ISC-forensic-challenge-traffic.pcap.zip \
    https://www.malware-traffic-analysis.net/2021/09/10/2021-09-10-traffic-analysis-exercise.pcap.zip \
    https://www.malware-traffic-analysis.net/2021/08/19/2021-08-19-traffic-analysis-exercise.pcap.zip \
    https://www.malware-traffic-analysis.net/2021/07/14/2021-07-traffic-analysis-exercise.pcap.zip \
    https://www.malware-traffic-analysis.net/2021/02/08/2021-02-08-traffic-analysis-exercise.pcap.zip \
    https://www.malware-traffic-analysis.net/2021/01/21/2021-01-21-traffic-analysis-exercise.pcap.zip"

cd ~/Downloads || exit

echo "Download sample pcap files from https://www.malware-traffic-analysis.net/ and save them in ~/Downloads."
status=0
for url in ${URLS}; do
    file="${url##*/}"
    # The password is infected_ and the date of the blog post, which is in the
    # URL: https://<host>/YYYY/MM/DD/<file>. The file name isn't enough.
    password="infected_$(echo "${url}" | cut -d/ -f4-6 | tr -d /)"
    tmp_dir=$(mktemp -d)
    echo "Download ${url}"
    if ! wget -O "${tmp_dir}/${file}" "${url}" > /dev/null 2>&1; then
        echo "Couldn't download ${url}" >&2
        status=1
    elif ! unzip -n -P "${password}" "${tmp_dir}/${file}" > /dev/null 2>&1; then
        echo "Couldn't unzip ${file} with password ${password}" >&2
        status=1
    fi
    rm -rf "${tmp_dir}"
done
exit "${status}"
