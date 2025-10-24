/**
 * Service B - Data Processing Service
 * Receives data from Service A, processes it, and returns results
 */

const express = require('express');
const cors = require('cors');
const axios = require('axios');
const os = require('os');

const app = express();
const PORT = process.env.PORT || 3001;
const SERVICE_A_URL = process.env.SERVICE_A_URL || 'http://localhost:5000';

app.use(cors());
app.use(express.json());

// Logging middleware
app.use((req, res, next) => {
    console.log(`[${new Date().toISOString()}] ${req.method} ${req.path}`);
    next();
});

// Health check endpoint
app.get('/health', (req, res) => {
    res.json({
        service: 'service-b',
        status: 'healthy',
        timestamp: new Date().toISOString()
    });
});

// Process data endpoint
app.post('/api/process', async (req, res) => {
    try {
        const { session_id, data, timestamp } = req.body;
        
        console.log(`Processing data for session: ${session_id}`);
        
        // Simulate data processing
        const processedData = {
            original: data,
            processed: {
                ...data,
                processed_at: new Date().toISOString(),
                processed_by: os.hostname(),
                word_count: JSON.stringify(data).length,
                hash: require('crypto')
                    .createHash('md5')
                    .update(JSON.stringify(data))
                    .digest('hex')
            }
        };
        
        // Simulate some processing time
        await new Promise(resolve => setTimeout(resolve, 100));
        
        res.json({
            success: true,
            session_id: session_id,
            message: 'Data processed successfully',
            service_b_timestamp: new Date().toISOString(),
            service_a_timestamp: timestamp,
            result: processedData,
            processing_time_ms: 100
        });
        
    } catch (error) {
        console.error('Error processing data:', error);
        res.status(500).json({
            success: false,
            error: error.message
        });
    }
});

// Call Service A to verify session
app.get('/api/verify-session/:sessionId', async (req, res) => {
    try {
        const sessionId = req.params.sessionId;
        
        console.log(`Verifying session ${sessionId} with Service A`);
        
        const response = await axios.get(
            `${SERVICE_A_URL}/api/session/${sessionId}`,
            { timeout: 5000 }
        );
        
        res.json({
            success: true,
            message: 'Session verified with Service A',
            service_b_timestamp: new Date().toISOString(),
            service_a_response: response.data
        });
        
    } catch (error) {
        console.error('Error verifying session:', error.message);
        
        if (error.response) {
            res.status(error.response.status).json({
                success: false,
                error: 'Service A returned error',
                details: error.response.data
            });
        } else {
            res.status(503).json({
                success: false,
                error: 'Failed to communicate with Service A',
                details: error.message
            });
        }
    }
});

// Calculate statistics on data
app.post('/api/calculate', (req, res) => {
    try {
        const { numbers } = req.body;
        
        if (!Array.isArray(numbers)) {
            return res.status(400).json({
                success: false,
                error: 'Expected array of numbers'
            });
        }
        
        const sum = numbers.reduce((a, b) => a + b, 0);
        const avg = numbers.length > 0 ? sum / numbers.length : 0;
        const min = Math.min(...numbers);
        const max = Math.max(...numbers);
        
        res.json({
            success: true,
            result: {
                count: numbers.length,
                sum,
                average: avg,
                min,
                max,
                processed_by: os.hostname(),
                timestamp: new Date().toISOString()
            }
        });
        
    } catch (error) {
        console.error('Error calculating:', error);
        res.status(500).json({
            success: false,
            error: error.message
        });
    }
});

// Get pod information
app.get('/api/pod-info', (req, res) => {
    res.json({
        service: 'service-b',
        pod_name: process.env.HOSTNAME || os.hostname(),
        pod_ip: process.env.POD_IP || 'unknown',
        node_name: process.env.NODE_NAME || 'unknown',
        namespace: process.env.NAMESPACE || 'default',
        timestamp: new Date().toISOString()
    });
});

// Send data to Service A
app.post('/api/send-to-service-a', async (req, res) => {
    try {
        const { data } = req.body;
        
        console.log('Sending data to Service A');
        
        const response = await axios.post(
            `${SERVICE_A_URL}/api/process-data`,
            {
                session_id: null,
                payload: {
                    from_service_b: true,
                    data: data,
                    sent_at: new Date().toISOString()
                }
            },
            { timeout: 5000 }
        );
        
        res.json({
            success: true,
            message: 'Data sent to Service A',
            service_a_response: response.data
        });
        
    } catch (error) {
        console.error('Error sending to Service A:', error.message);
        res.status(503).json({
            success: false,
            error: 'Failed to communicate with Service A',
            details: error.message
        });
    }
});

// Start server
app.listen(PORT, '0.0.0.0', () => {
    console.log(`Service B listening on port ${PORT}`);
    console.log(`Service A URL: ${SERVICE_A_URL}`);
    console.log(`Hostname: ${os.hostname()}`);
});

