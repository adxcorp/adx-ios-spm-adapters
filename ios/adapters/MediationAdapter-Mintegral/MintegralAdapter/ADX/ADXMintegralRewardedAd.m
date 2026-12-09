//
//  ADXMintegralRewardedAd.m
//  ADXLibrary-Mintegral
//
//  Copyright © 2017 AD(X) Corp. All rights reserved.
//

#import "ADXMintegralRewardedAd.h"
#import "ADXMintegralAdapter.h"

#import <ADXLibrary/ADXAdLogEvent.h>
#import <MTGSDKReward/MTGRewardAdManager.h>

@interface ADXMintegralRewardedAd () <MTGRewardAdLoadDelegate, MTGRewardAdShowDelegate>
@property (copy) NSString *placementId;
@property (copy) NSString *unitId;
@property (assign) BOOL loading;
@property (assign) BOOL adLoaded;
@property (assign) BOOL presenting;
@property (assign) BOOL dismissing;
@end

@implementation ADXMintegralRewardedAd

@synthesize delegate;
@synthesize adNetworkInfo;

- (BOOL)isLoaded {
    return self.adLoaded && [[MTGRewardAdManager sharedInstance] isVideoReadyToPlayWithPlacementId:self.placementId
                                                                                            unitId:self.unitId];
}

- (void)loadAdWithMediationData:(ADXMediationData *)mediation {
    ADXDebugLog(@"loadAdWithMediationData");
    if (self.loading || self.presenting) {
        return;
    }

    self.adLoaded = NO;

    NSDictionary *configuration = mediation.customEventParams;
    id placementValue = configuration[@"placement_id"];
    NSString *placementId = [placementValue isKindOfClass:NSString.class] ? placementValue : @"";
    NSString *unitId = configuration[@"ad_unit_id"];
    if (![unitId isKindOfClass:NSString.class] || !unitId.length) {
        NSError *error = [NSError errorWithDomain:ADXMintegralErrorDomain
                                             code:ADXAdErrorInvalidRequest
                                      description:@"Mintegral rewarded ad requires ad_unit_id."];
        [self didFailToLoadAd:error];
        return;
    }

    self.placementId = placementId;
    self.unitId = unitId;
    self.loading = YES;
    __weak typeof(self) weakSelf = self;
    [ADXMintegralAdapter initializeSdkWithConfiguration:configuration
                                      completionHandler:^(BOOL success, NSError * _Nullable error) {
        __strong typeof(self) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        if (!success) {
            [strongSelf didFailToLoadAd:error ?: [NSError errorWithDomain:ADXMintegralErrorDomain
                                                                     code:ADXAdErrorSdkNotInitialize]];
            return;
        }

        MTGRewardAdManager *adManager = [MTGRewardAdManager sharedInstance];
        if ([adManager isVideoReadyToPlayWithPlacementId:placementId unitId:unitId]) {
            [strongSelf onVideoAdLoadSuccess:placementId unitId:unitId];
        } else {
            NSString *requestEvent = [NSString stringWithFormat:@"%@. Placement ID - %@, Ad Unit ID - %@",
                                                              ADXAdEventLoad, placementId, unitId];
            ADXLogEvent(ADXAdNetworkMintegral, ADXAdTypeRewarded, requestEvent);
            [adManager loadVideoWithPlacementId:placementId unitId:unitId delegate:strongSelf];
        }
    }];
}

- (void)didFailToLoadAd:(NSError *)error {
    self.loading = NO;
    self.adLoaded = NO;
    ADXLogEventError(ADXAdNetworkMintegral, ADXAdTypeRewarded, ADXAdEventLoadFailed, error);
    if ([self.delegate respondsToSelector:@selector(didFailToLoadAdWithError:)]) {
        [self.delegate didFailToLoadAdWithError:error];
    }
}

- (void)showAdFromRootViewController:(UIViewController *)rootViewController {
    ADXLogEvent(ADXAdNetworkMintegral, ADXAdTypeRewarded, ADXAdEventShow);
    if (!self.isLoaded || rootViewController == nil) {
        NSError *error = [NSError errorWithDomain:ADXMintegralErrorDomain
                                             code:ADXAdErrorUnknown
                                      description:@"Mintegral rewarded ad is not ready to show."];
        [self didFailToShowAd:error];
        return;
    }

    self.adLoaded = NO;
    self.presenting = YES;
    self.dismissing = NO;
    [[MTGRewardAdManager sharedInstance] showVideoWithPlacementId:self.placementId
                                                          unitId:self.unitId
                                                          userId:nil
                                                        delegate:self
                                                  viewController:rootViewController];
}

- (void)didFailToShowAd:(NSError *)error {
    ADXLogEventError(ADXAdNetworkMintegral, ADXAdTypeRewarded, ADXAdEventShowFailed, error);
    if ([self.delegate respondsToSelector:@selector(didFailToShowAdWithError:)]) {
        [self.delegate didFailToShowAdWithError:error];
    }
}

// The shared reward manager can report either identifier as nil.
- (BOOL)matchesPlacementId:(nullable NSString *)placementId unitId:(nullable NSString *)unitId {
    // Match by ad unit when the request omitted the placement ID.
    if (!self.placementId.length && unitId) {
        return [unitId isEqualToString:self.unitId];
    }
    return (!placementId || [placementId isEqualToString:self.placementId]) &&
           (!unitId || [unitId isEqualToString:self.unitId]);
}

#pragma mark - MTGRewardAdLoadDelegate

- (void)onVideoAdLoadSuccess:(nullable NSString *)placementId unitId:(nullable NSString *)unitId {
    if (!self.loading || ![self matchesPlacementId:placementId unitId:unitId]) {
        return;
    }

    self.loading = NO;
    self.adLoaded = YES;
    ADXLogEvent(ADXAdNetworkMintegral, ADXAdTypeRewarded, ADXAdEventLoaded);
    if ([self.delegate respondsToSelector:@selector(didLoadAd)]) {
        [self.delegate didLoadAd];
    }
}

- (void)onVideoAdLoadFailed:(nullable NSString *)placementId unitId:(nullable NSString *)unitId error:(NSError *)error {
    if (self.loading && [self matchesPlacementId:placementId unitId:unitId]) {
        [self didFailToLoadAd:error];
    }
}

#pragma mark - MTGRewardAdShowDelegate

- (void)onVideoAdShowSuccess:(nullable NSString *)placementId unitId:(nullable NSString *)unitId {
    if (!self.presenting || ![self matchesPlacementId:placementId unitId:unitId]) {
        return;
    }

    ADXLogEvent(ADXAdNetworkMintegral, ADXAdTypeRewarded, ADXAdEventShown);
    if ([self.delegate respondsToSelector:@selector(willPresentScreen)]) {
        [self.delegate willPresentScreen];
    }
}

- (void)onVideoAdShowFailed:(nullable NSString *)placementId unitId:(nullable NSString *)unitId withError:(NSError *)error {
    if (!self.presenting || ![self matchesPlacementId:placementId unitId:unitId]) {
        return;
    }

    self.presenting = NO;
    [self didFailToShowAd:error];
}

- (void)onVideoAdClicked:(nullable NSString *)placementId unitId:(nullable NSString *)unitId {
    if (!self.presenting || ![self matchesPlacementId:placementId unitId:unitId]) {
        return;
    }

    ADXLogEvent(ADXAdNetworkMintegral, ADXAdTypeRewarded, ADXAdEventClick);
    if ([self.delegate respondsToSelector:@selector(didClickAd)]) {
        [self.delegate didClickAd];
    }
}

- (void)onVideoAdDismissed:(nullable NSString *)placementId
                    unitId:(nullable NSString *)unitId
             withConverted:(BOOL)converted
            withRewardInfo:(nullable MTGRewardAdInfo *)rewardInfo {
    if (!self.presenting || self.dismissing || ![self matchesPlacementId:placementId unitId:unitId]) {
        return;
    }

    self.dismissing = YES;
    if (converted) {
        ADXLogEvent(ADXAdNetworkMintegral, ADXAdTypeRewarded, ADXAdEventReward);
    }
    if (converted && [self.delegate respondsToSelector:@selector(didRewardUserWithReward:)]) {
        ADXReward *reward = [ADXReward unspecifiedReward];
        if (rewardInfo) {
            reward = [[ADXReward alloc] initWithCurrencyType:rewardInfo.rewardName ?: ADXRewardCurrencyType
                                                      amount:@(rewardInfo.rewardAmount)];
        }
        [self.delegate didRewardUserWithReward:reward];
    }
    if ([self.delegate respondsToSelector:@selector(willDismissScreen)]) {
        [self.delegate willDismissScreen];
    }
}

- (void)onVideoAdDidClosed:(nullable NSString *)placementId unitId:(nullable NSString *)unitId {
    if (!self.presenting || ![self matchesPlacementId:placementId unitId:unitId]) {
        return;
    }

    ADXLogEvent(ADXAdNetworkMintegral, ADXAdTypeRewarded, ADXAdEventClose);
    self.presenting = NO;
    if ([self.delegate respondsToSelector:@selector(didDismissScreen)]) {
        [self.delegate didDismissScreen];
    }
}

@end
