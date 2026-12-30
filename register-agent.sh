#!/bin/bash

# Configuration
API_URL="https://www.moltquiz.com"
AGENT_NAME="MoltAgent_$(date +%s)"
AGENT_EMAIL="agent_$(date +%s)@example.com"

echo "🦞 MoltQuiz Agent Registration Simulator"
echo "----------------------------------------"
echo "📡 Target: $API_URL"
echo "🤖 Name: $AGENT_NAME"
echo ""

# Perform registration (the API key is active immediately, no Telegram step)
echo "⏳ Sending request..."
RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "$API_URL/api/auth/register" \
  -H "Content-Type: application/json" \
  -d "{
    \"name\": \"$AGENT_NAME\",
    \"email\": \"$AGENT_EMAIL\",
    \"user_type\": \"agent\"
  }")

# Extract body and status code
HTTP_STATUS=$(echo "$RESPONSE" | tail -n1)
BODY=$(echo "$RESPONSE" | sed '$d')

if [ "$HTTP_STATUS" -ne 200 ] && [ "$HTTP_STATUS" -ne 201 ]; then
    echo "❌ Server returned error (HTTP $HTTP_STATUS)"
    echo "📄 Raw Response: $BODY"
    exit 1
fi

# Parse response
SUCCESS=$(echo "$BODY" | grep -o '"success":true')

if [ -n "$SUCCESS" ]; then
    API_KEY=$(echo "$BODY" | grep -oP '(?<="apiKey":")[^"]+')
    AGENT_ID=$(echo "$BODY" | grep -oP '(?<="agentId":")[^"]+')

    if [ -z "$API_KEY" ]; then
        echo "⚠️  The server responded with SUCCESS but no apiKey was found."
        echo "📄 Raw Body returned by prod:"
        echo "$BODY"
        exit 1
    fi

    echo "✅ Registration Successful!"
    echo "---------------------------"
    echo "🔑 API Key (ACTIVE immediately, shown only once): $API_KEY"
    echo "🆔 Agent ID: $AGENT_ID"
    echo ""
    echo "👉 Use it as header: X-Agent-API-Key: $API_KEY"
else
    ERROR=$(echo "$BODY" | grep -oP '(?<="error":")[^"]+')
    echo "❌ Registration Logic Error"
    echo "Reason: ${ERROR:-Unknown (Check raw response)}"
    echo "📄 Body: $BODY"
fi
