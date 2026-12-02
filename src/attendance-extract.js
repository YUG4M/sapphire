(function () {
    function text(node) { return node ? (node.innerText || node.textContent || '').replace(/\s+/g, ' ').trim() : ''; }
    if (document.querySelector('input[type="password"]') || /\/login\//.test(location.pathname))
        return JSON.stringify({needsLogin: true, rows: []});
    var rows = [];
    document.querySelectorAll('table').forEach(function (table) {
        var headerRow = table.querySelector('thead tr') || table.querySelector('tr');
        var headers = headerRow ? Array.from(headerRow.querySelectorAll('th,td')).map(function (el) { return text(el).toLowerCase(); }) : [];
        if (!headers.some(function (h) { return /attendance|percentage|percent|points|sessions/.test(h); })) return;
        table.querySelectorAll('tr').forEach(function (row) {
            if (row === headerRow) return;
            var cells = Array.from(row.querySelectorAll(':scope > td'));
            if (cells.length < 2) return;
            var courseIndex = headers.findIndex(function (h) { return /course|subject|description/.test(h); });
            if (courseIndex < 0) return;
            var name = text(cells[courseIndex]);
            if (!name || /^(total|all courses)$/i.test(name)) return;
            var link = cells[courseIndex].querySelector('a[href]');
            var result = {courseName: name, courseUrl: link ? link.href : '', measure: 'percentage', percent: -1};
            var attended = -1, total = -1;
            cells.forEach(function (cell, index) {
                var h = headers[index] || '', value = text(cell);
                var percent = value.match(/(\d+(?:\.\d+)?)\s*%/);
                if (percent && /attendance|percent|percentage/.test(h)) result.percent = Number(percent[1]);
                var ratio = value.match(/^(\d+(?:\.\d+)?)\s*\/\s*(\d+(?:\.\d+)?)$/);
                if (ratio && /points|marks/.test(h)) {
                    result.measure = 'points'; result.pointsEarned = Number(ratio[1]); result.pointsPossible = Number(ratio[2]);
                } else if (ratio && /sessions|classes/.test(h) && !/points|marks/.test(h)) {
                    attended = Number(ratio[1]); total = Number(ratio[2]);
                }
                if (/^(attended|present)( sessions| classes)?$/.test(h) && /^\d+$/.test(value)) attended = Number(value);
                if (/^(total|held)( sessions| classes)$|^sessions taken$/.test(h) && /^\d+$/.test(value)) total = Number(value);
            });
            if (result.measure !== 'points' && attended >= 0 && total > 0) {
                result.measure = 'sessions'; result.attended = attended; result.total = total;
            }
            if (result.percent >= 0 || result.measure !== 'percentage') rows.push(result);
        });
    });
    return JSON.stringify({needsLogin: false, rows: rows});
})()
