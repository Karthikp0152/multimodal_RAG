"""rag-start: start the RAG server and point CloudFront at its new address.

Two ways it runs:
- From the website (GET /launch through CloudFront -> Function URL): replies at
  once with 202 "starting" and hands the slow work to a background copy of itself,
  so the browser and CloudFront never wait 1-2 minutes.
- Directly (console Test, or that background copy): does the work itself:
  start the server, wait until it runs, update CloudFront's `rag-ec2` origin.
"""
import json
import os

import boto3

INSTANCE_ID = os.environ["INSTANCE_ID"]
DISTRIBUTION_ID = os.environ["DISTRIBUTION_ID"]
ORIGIN_ID = os.environ.get("ORIGIN_ID", "rag-ec2")

ec2 = boto3.client("ec2")
cloudfront = boto3.client("cloudfront")
lambda_client = boto3.client("lambda")


def instance_state():
    reservations = ec2.describe_instances(InstanceIds=[INSTANCE_ID])["Reservations"]
    instance = reservations[0]["Instances"][0]
    return instance["State"]["Name"], instance.get("PublicDnsName", "")


def start_server():
    state, _ = instance_state()
    if state == "stopping":
        ec2.get_waiter("instance_stopped").wait(InstanceIds=[INSTANCE_ID])
        state = "stopped"
    if state == "stopped":
        ec2.start_instances(InstanceIds=[INSTANCE_ID])
    ec2.get_waiter("instance_running").wait(
        InstanceIds=[INSTANCE_ID], WaiterConfig={"Delay": 5, "MaxAttempts": 24}
    )
    _, dns = instance_state()
    return dns


def point_cloudfront_at(dns):
    response = cloudfront.get_distribution_config(Id=DISTRIBUTION_ID)
    config, etag = response["DistributionConfig"], response["ETag"]
    origin = next(o for o in config["Origins"]["Items"] if o["Id"] == ORIGIN_ID)
    if origin["DomainName"] == dns:
        return False
    origin["DomainName"] = dns
    cloudfront.update_distribution(Id=DISTRIBUTION_ID, IfMatch=etag, DistributionConfig=config)
    return True


def do_the_work():
    dns = start_server()
    if not dns:
        return reply(500, {"status": "error", "message": "Server has no public DNS name"})
    updated = point_cloudfront_at(dns)
    return reply(200, {"status": "running", "server": dns, "cloudfront_updated": updated})


def lambda_handler(event, context):
    came_from_web = "requestContext" in event  # Function URL requests carry this
    if not came_from_web:
        return do_the_work()

    # Website call: answer fast, do the slow part in a background copy of
    # this function (InvocationType="Event" = don't wait for it to finish).
    state, _ = instance_state()
    lambda_client.invoke(FunctionName=context.function_name, InvocationType="Event", Payload=b"{}")
    return reply(202, {"status": "running" if state == "running" else "starting"})


def reply(code, body):
    return {
        "statusCode": code,
        "headers": {"Content-Type": "application/json", "Cache-Control": "no-store"},
        "body": json.dumps(body),
    }
