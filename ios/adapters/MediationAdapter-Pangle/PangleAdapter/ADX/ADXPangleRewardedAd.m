//
//  ADXPangleRewardedAd.m
//  ADXLibrary-Pangle
//
//  Copyright © 2017 AD(X) Corp. All rights reserved.
//

#import <ADXLibrary/ADXAdError.h>
#import "ADXPangleRewardedAd.h"
#import "ADXPangleAdapter.h"

#import <ADXLibrary/ADXAdLogEvent.h>

@interface ADXPangleRewardedAd () <PAGRewardedAdDelegate>
@property (assign) BOOL adLoaded;
@property (assign) BOOL rewardGranted;
@property (strong) PAGRewardedAd *rewardedAd;
@end

@implementation ADXPangleRewardedAd

@synthesize delegate;
@synthesize adNetworkInfo;

- (BOOL)isLoaded {
    return self.adLoaded && self.rewardedAd != nil;
}

- (void)dealloc {
    ADXDebugLog(@"dealloc");
}

- (void)loadAdWithMediationData:(ADXMediationData *)mediation {
    ADXDebugLog(@"loadAdWithMediationData");
    [self prepareToLoadNewAd];

    __weak typeof(self) weakSelf = self;
    [ADXPangleAdapter initializeSdkWithConfiguration:mediation.customEventParams
                                   completionHandler:^(BOOL success, NSError * _Nullable error) {
        __strong typeof(self) strongSelf = weakSelf;
        if (error || success == NO) {
            [strongSelf didFailToLoadAdWithCode:ADXAdErrorSdkNotInitialize
                                  description:error.localizedDescription ?: @"Pangle SDK initialization failed."];
            return;
        }

        NSString *placementId = [mediation.customEventParams objectForKey:@"placement_id"];
        [strongSelf requestAdWithPlacementId:placementId];
    }];
}

- (void)requestAdWithPlacementId:(NSString *)placementId {
    if (![placementId isKindOfClass:NSString.class] || !placementId.length) {
        [self didFailToLoadAdWithCode:ADXAdErrorInvalidRequest
                         description:@"Placement ID must be a nonempty string."];
        return;
    }

    __weak typeof(self) weakSelf = self;
    PAGRewardedRequest *request = [PAGRewardedRequest request];
    NSString *requestEvent = [NSString stringWithFormat:@"%@. Placement ID - %@",
                                                      ADXAdEventLoad, placementId];
    ADXLogEvent(ADXAdNetworkPangle, ADXAdTypeRewarded, requestEvent);
    [PAGRewardedAd loadAdWithSlotID:placementId
                           request:request
                 completionHandler:^(PAGRewardedAd * _Nullable rewardedAd, NSError * _Nullable error) {
        __strong typeof(self) strongSelf = weakSelf;
        if (error || rewardedAd == nil) {
            [strongSelf didFailToLoadAdWithCode:ADXAdErrorNoFill
                                  description:error.localizedDescription ?: @"Pangle rewarded ad load failed."];
            return;
        }

        strongSelf.rewardedAd = rewardedAd;
        strongSelf.rewardedAd.delegate = strongSelf;
        strongSelf.adLoaded = YES;

        ADXLogEvent(ADXAdNetworkPangle, ADXAdTypeRewarded, ADXAdEventLoaded);
        if ([strongSelf.delegate respondsToSelector:@selector(didLoadAd)]) {
            [strongSelf.delegate didLoadAd];
        }
    }];
}

- (void)didFailToLoadAdWithCode:(ADXAdErrorCode)code description:(NSString *)description {
    NSError *error = [NSError errorWithDomain:ADXPangleErrorDomain code:code description:description];
    ADXLogEventError(ADXAdNetworkPangle, ADXAdTypeRewarded, ADXAdEventLoadFailed, error);
    if ([self.delegate respondsToSelector:@selector(didFailToLoadAdWithError:)]) {
        [self.delegate didFailToLoadAdWithError:error];
    }
}

- (void)showAdFromRootViewController:(UIViewController *)rootViewController {
    ADXLogEvent(ADXAdNetworkPangle, ADXAdTypeRewarded, ADXAdEventShow);
    if (!self.isLoaded || rootViewController == nil) {
        ADXLogEventError(ADXAdNetworkPangle, ADXAdTypeRewarded, ADXAdEventShowFailed, @"Rewarded ad is not ready to be presented.");
        if ([self.delegate respondsToSelector:@selector(didFailToShowAdWithError:)]) {
            NSError *error = [NSError errorWithDomain:ADXPangleErrorDomain code:ADXAdErrorUnknown];
            [self.delegate didFailToShowAdWithError:error];
        }
        return;
    }

    self.adLoaded = NO;
    [self.rewardedAd presentFromRootViewController:rootViewController];
}

- (void)prepareToLoadNewAd {
    self.adLoaded = NO;
    self.rewardGranted = NO;
    self.rewardedAd.delegate = nil;
    self.rewardedAd = nil;
}

#pragma mark - PAGRewardedAdDelegate

- (void)adDidShow:(id<PAGAdProtocol>)ad {
    ADXLogEvent(ADXAdNetworkPangle, ADXAdTypeRewarded, ADXAdEventShown);
    if ([self.delegate respondsToSelector:@selector(willPresentScreen)]) {
        [self.delegate willPresentScreen];
    }
}

- (void)adDidClick:(id<PAGAdProtocol>)ad {
    ADXLogEvent(ADXAdNetworkPangle, ADXAdTypeRewarded, ADXAdEventClick);
    if ([self.delegate respondsToSelector:@selector(didClickAd)]) {
        [self.delegate didClickAd];
    }
}

- (void)rewardedAd:(PAGRewardedAd *)rewardedAd userDidEarnReward:(PAGRewardModel *)rewardModel {
    if (rewardedAd != self.rewardedAd || self.rewardGranted) {
        return;
    }

    self.rewardGranted = YES;
    ADXLogEvent(ADXAdNetworkPangle, ADXAdTypeRewarded, ADXAdEventReward);
    if ([self.delegate respondsToSelector:@selector(didRewardUserWithReward:)]) {
        ADXReward *reward = [[ADXReward alloc] initWithCurrencyType:rewardModel.rewardName
                                                            amount:@(rewardModel.rewardAmount)];
        [self.delegate didRewardUserWithReward:reward];
    }
}

- (void)rewardedAd:(PAGRewardedAd *)rewardedAd userEarnRewardFailWithError:(NSError *)error {
    ADXLogEventError(ADXAdNetworkPangle, ADXAdTypeRewarded, @"failed to earn reward", error);
}

- (void)adDidDismiss:(id<PAGAdProtocol>)ad {
    ADXLogEvent(ADXAdNetworkPangle, ADXAdTypeRewarded, ADXAdEventClose);
    [self prepareToLoadNewAd];

    if ([self.delegate respondsToSelector:@selector(willDismissScreen)]) {
        [self.delegate willDismissScreen];
    }
    if ([self.delegate respondsToSelector:@selector(didDismissScreen)]) {
        [self.delegate didDismissScreen];
    }
}

- (void)adDidShowFail:(id<PAGAdProtocol>)ad error:(NSError *)error {
    ADXLogEventError(ADXAdNetworkPangle, ADXAdTypeRewarded, ADXAdEventShowFailed, error);
    [self prepareToLoadNewAd];

    if ([self.delegate respondsToSelector:@selector(didFailToShowAdWithError:)]) {
        NSError *anError = [NSError errorWithDomain:ADXPangleErrorDomain
                                               code:ADXAdErrorUnknown
                                        description:error.localizedDescription];
        [self.delegate didFailToShowAdWithError:anError];
    }
}

@end
