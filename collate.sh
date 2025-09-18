#!/bin/bash

QUEUE_POPULATOR_LAMBDA="queue-populator"
OUTPUT_BUCKET="cs218-final-output-bucket-id"
INPUT_BUCKET="cs218-final-input-bucket-id"
QUEUE_URL=$(aws cloudformation describe-stacks \
    --stack-name cs218-final-resources \
    --query "Stacks[0].Outputs[?OutputKey=='SQSQueueUrl'].OutputValue" \
    --output text)
TEMP_DIR="/tmp/csv_files"
OUTPUT_CSV_FILE="./output.csv"
AWS_REGION="us-west-2"
PAYLOAD=$(jq -n \
    --arg input_bucket "$INPUT_BUCKET" \
    --arg queue_url "$QUEUE_URL" \
    --arg output_bucket "$OUTPUT_BUCKET" \
    '{
        input_bucket: $input_bucket,
        queue_url: $queue_url,
        output_bucket: $output_bucket
    }')


echo "Triggering Queue Populating Lambda function: $QUEUE_POPULATOR_LAMBDA..."
aws lambda invoke \
    --function-name "$QUEUE_POPULATOR_LAMBDA" \
    --region "$AWS_REGION" \
    --payload "$PAYLOAD" \
    --cli-binary-format raw-in-base64-out \
    output.json

if [[ $? -ne 0 ]]; then
    echo "Error invoking $QUEUE_POPULATOR_LAMBDA."
    exit 1
fi
echo "Queue Populating Lambda triggered successfully."

echo "Processing..."
SQS_QUEUE_URL=$(aws cloudformation describe-stacks \
    --stack-name cs218-final-resources \
    --region $AWS_REGION \
    --query "Stacks[0].Outputs[?OutputKey=='SQSQueueUrl'].OutputValue" \
    --output text)
echo "SQS Queue URL: $SQS_QUEUE_URL"
if [[ -z "$SQS_QUEUE_URL" ]]; then
    echo "Failed to fetch SQS queue URL!"
    exit 1
fi

sleep 10
echo "Downloading .csv files from output S3 bucket: $OUTPUT_BUCKET..."

sleep 10
mkdir -p $TEMP_DIR
aws s3 sync s3://$OUTPUT_BUCKET/csv_files/ $TEMP_DIR --region $AWS_REGION
if [[ $? -ne 0 ]]; then
    echo "Error downloading files from S3 bucket!"
    exit 1
fi
echo "Downloaded files to $TEMP_DIR."

echo "Downloaded files list in $TEMP_DIR:"
ls -R $TEMP_DIR

echo "Collating CSV files..."
if [[ -f $OUTPUT_CSV_FILE ]]; then
    rm $OUTPUT_CSV_FILE 
fi

FIRST_FILE=true
for file in $(find $TEMP_DIR -name "*.csv"); do
    echo "Processing file: $file"  
    if [[ $FIRST_FILE == true ]]; then
        cat "$file" > $OUTPUT_CSV_FILE 
        FIRST_FILE=false
    else
        tail -n +2 "$file" >> $OUTPUT_CSV_FILE 
    fi
done

rm -r $TEMP_DIR
echo "All CSV files are successfully collated, saved as $OUTPUT_CSV_FILE."


