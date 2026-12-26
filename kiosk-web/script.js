// Fullscreen Trigger
document.getElementById('init-overlay').addEventListener('click', function() {
    const docEl = document.documentElement;
    if (docEl.requestFullscreen) { docEl.requestFullscreen(); }
    else if (docEl.webkitRequestFullscreen) { docEl.webkitRequestFullscreen(); }
    
    if (screen.orientation && screen.orientation.lock) {
        screen.orientation.lock('landscape').catch(e => console.log(e));
    }
    this.style.display = 'none';
});

// Time and Date
function updateClock() {
    const now = new Date();
    const timeString = now.toLocaleTimeString('en-US', { hour12: false, hour: '2-digit', minute: '2-digit' });
    document.getElementById('clock-display').textContent = timeString;
    const dateString = now.toLocaleDateString('en-GB', { day: '2-digit', month: '2-digit', year: 'numeric' });
    document.getElementById('date-display').textContent = dateString.replace(/\//g, '.');
}

function formatUptime(seconds) {
    const h = Math.floor(seconds / 3600).toString().padStart(2, '0');
    const m = Math.floor((seconds % 3600) / 60).toString().padStart(2, '0');
    const s = Math.floor(seconds % 60).toString().padStart(2, '0');
    return `${h}:${m}:${s}`;
}

// System Stats from Backend
async function updateSystemStats() {
    try {
        const res = await fetch('data.json?t=' + new Date().getTime());
        const data = await res.json();
        
        // RAM (from KB to GB)
        const ramTotalGB = (data.ramTotal / 1048576).toFixed(2);
        const ramUsedGB = (data.ramUsed / 1048576).toFixed(2);
        const ramPercent = Math.round((data.ramUsed / data.ramTotal) * 100);
        
        document.getElementById('ram-text').textContent = `${ramUsedGB} GB / ${ramTotalGB} GB`;
        document.getElementById('ram-bar').style.width = `${ramPercent}%`;

        // Storage (from KB to GB)
        const storTotalGB = (data.storTotal / 1048576).toFixed(2);
        const storUsedGB = (data.storUsed / 1048576).toFixed(2);
        const storPercent = Math.round((data.storUsed / data.storTotal) * 100);

        document.getElementById('stor-text').textContent = `${storUsedGB} GB / ${storTotalGB} GB`;
        document.getElementById('stor-bar').style.width = `${storPercent}%`;
        
        // Uptime & IP
        if (data.uptime) document.getElementById('uptime').textContent = formatUptime(data.uptime);
        if (data.ipAddress) document.getElementById('ip-address').textContent = data.ipAddress;
        
    } catch(e) {
        console.error("Backend offline", e);
    }
}

// Routing (Tab Switching)
const tabs = document.querySelectorAll('.task');
const pages = document.querySelectorAll('.page');

tabs.forEach(tab => {
    tab.addEventListener('click', function() {
        const targetId = this.getAttribute('data-target');
        
        // Update active tab
        tabs.forEach(t => t.classList.remove('active'));
        this.classList.add('active');
        
        // Update active page
        pages.forEach(p => p.classList.remove('active'));
        document.getElementById(targetId).classList.add('active');
    });
});

// Interactions
document.getElementById('enter-btn').addEventListener('click', function() {
    alert("SYSTEM LAUNCH INITIATED...\n(Main App module not yet loaded)");
});

const toggles = document.querySelectorAll('.toggle-btn');
toggles.forEach(btn => {
    btn.addEventListener('click', function() {
        if(this.classList.contains('active')) {
            this.classList.remove('active');
            this.textContent = 'OFF';
        } else {
            this.classList.add('active');
            this.textContent = 'ON';
        }
    });
});

setInterval(updateClock, 1000);
setInterval(updateSystemStats, 3000);
updateClock();
